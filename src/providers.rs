//! Optional local services. Only connect to loopback, without proxies or redirects.
use serde_json::{Value, json};
use std::io::{self, Write};
use std::process::{Command, Stdio};

fn post(args: &[&str], body: &[u8], timeout: &str) -> io::Result<Value> {
    let mut child = Command::new(if cfg!(windows) {
        "curl.exe"
    } else {
        "/usr/bin/curl"
    })
    .args([
        "-q",
        "--noproxy",
        "*",
        "--silent",
        "--show-error",
        "--fail",
        "--max-time",
        timeout,
    ])
    .args(args)
    .stdin(Stdio::piped())
    .stdout(Stdio::piped())
    .spawn()?;
    let result = child.stdin.take().unwrap().write_all(body);
    let output = child.wait_with_output()?;
    result?;
    if !output.status.success() {
        return Err(io::Error::other(
            "Local model unavailable. Check the server, port and model in Settings.",
        ));
    }
    Ok(serde_json::from_slice(&output.stdout)?)
}

fn wav(audio: &[f32]) -> Vec<u8> {
    let size = (audio.len() * 2) as u32;
    let mut bytes = b"RIFF".to_vec();
    bytes.extend((36 + size).to_le_bytes());
    bytes.extend(b"WAVEfmt ");
    bytes.extend(16u32.to_le_bytes());
    bytes.extend([1, 0, 1, 0]);
    bytes.extend(16000u32.to_le_bytes());
    bytes.extend(32000u32.to_le_bytes());
    bytes.extend([2, 0, 16, 0]);
    bytes.extend(b"data");
    bytes.extend(size.to_le_bytes());
    for s in audio {
        bytes.extend(((s * 32767.) as i16).to_le_bytes())
    }
    bytes
}

pub fn settings(key: &str, default_model: &str, default_port: u16) -> io::Result<(String, u16)> {
    let model =
        std::env::var(format!("TINYWHIS_{key}_MODEL")).unwrap_or_else(|_| default_model.into());
    let port =
        std::env::var(format!("TINYWHIS_{key}_PORT")).unwrap_or_else(|_| default_port.to_string());
    let port = port
        .parse::<u16>()
        .ok()
        .filter(|n| *n > 0)
        .ok_or_else(|| io::Error::other("Check the provider port in Settings."))?;
    if model.trim().is_empty() || model.len() > 200 || model.contains(char::is_control) {
        return Err(io::Error::other("Check the model name in Settings."));
    }
    Ok((model.trim().to_owned(), port))
}

pub fn whisper(
    audio: &[f32],
    language: Option<&str>,
    model: &str,
    port: u16,
) -> io::Result<String> {
    if let Some(weights) = std::env::var_os("TINYWHIS_WHISPER_FILE") {
        // The decoder can invent a word on an all-zero WAV. Only skip samples
        // that quantize to digital silence, preserving even very quiet speech.
        if audio.iter().all(|sample| ((*sample * 32767.) as i16) == 0) {
            return Ok(String::new());
        }
        let cli = std::env::current_exe()?.with_file_name("whisper-cli");
        let child = Command::new(cli)
            .arg("-m")
            .arg(weights)
            .args([
                "-l",
                language.unwrap_or("auto").split('-').next().unwrap(),
                "-nt",
                "-otxt",
                "-np",
                "-f",
                "-",
            ])
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()?;
        let limit = std::time::Duration::from_secs(30 + audio.len() as u64 / 8000);
        return decode(child, wav(audio), limit);
    }
    let field = format!("model={model}");
    let endpoint = format!("http://127.0.0.1:{port}/v1/audio/transcriptions");
    let mut args = vec![
        "-F",
        "file=@-;filename=audio.wav;type=audio/wav",
        "--form-string",
        &field,
    ];
    let lang;
    if let Some(code) = language {
        lang = format!("language={}", code.split('-').next().unwrap());
        args.extend(["--form-string", &lang]);
    }
    args.push(&endpoint);
    let data = post(&args, &wav(audio), "60")?;
    data["text"]
        .as_str()
        .map(|s| s.trim().to_owned())
        .ok_or_else(|| io::Error::other("Missing transcription"))
}

// Permit only additions at existing word boundaries. Preserve the exact bytes
// of every token, including signed numbers, URLs, paths and internal punctuation.
fn safe_format(original: &str, proposal: &str) -> bool {
    if original.is_empty()
        || proposal.len() > original.len() * 2 + 4
        || original.contains(['\n', '\t', '`'])
        || proposal.contains(['\r', '\t'])
    {
        return false;
    }
    let mut before = original.split(' ');
    let mut after = proposal.split([' ', '\n']).filter(|s| !s.is_empty());
    let mut added = false;
    while let Some(word) = before.next() {
        let Some(next) = after.next() else {
            return false;
        };
        if word == next {
            continue;
        }
        // The model may join a pause inside a sentence, never a decimal or abbreviation.
        if word.strip_suffix('.') == Some(next)
            && next.chars().all(char::is_alphabetic)
            && next.chars().count() > 2
            && !next.chars().all(char::is_uppercase)
            && before.clone().next().is_some()
        {
            added = true;
            continue;
        }
        let Some(mark) = next.strip_prefix(word) else {
            return false;
        };
        if !matches!(
            mark,
            "." | "," | "!" | "?" | ":" | ";" | "،" | "؛" | "؟" | "。"
        ) || !word.ends_with(char::is_alphabetic)
            || word.contains(['@', '/', '\\', '_', '.', '$', '#'])
            || word.chars().any(|c| c.is_numeric())
        {
            return false;
        }
        added = true;
    }
    after.next().is_none()
        && (added || proposal.contains('\n'))
        && !proposal.contains("  ")
        && !proposal.contains("\n\n\n")
        && !proposal.contains(" \n")
        && !proposal.contains("\n ")
}

pub fn punctuate(text: &str) -> io::Result<String> {
    if text.contains(['\n', '\t', '`']) || text.len() > 4096 {
        return Ok(text.to_owned());
    }
    let (model, port) = settings("OLLAMA", "qwen3:0.6b", 11434)?;
    // Check aliases before sending any transcript to an existing Ollama service.
    let lower = model.to_ascii_lowercase();
    if lower.ends_with(":cloud") || lower.ends_with("-cloud") {
        return Err(io::Error::other("Choose a local Ollama model."));
    }
    let metadata = post(
        &[
            "-H",
            "Content-Type: application/json",
            "--data-binary",
            "@-",
            &format!("http://127.0.0.1:{port}/api/show"),
        ],
        json!({"model":model}).to_string().as_bytes(),
        "3",
    )?;
    if !metadata["details"].is_object()
        || metadata.get("remote_host").is_some()
        || metadata.get("remote_model").is_some()
    {
        return Err(io::Error::other("Choose a local Ollama model."));
    }
    let body = json!({
        "model":model, "think":false, "stream":false,
        "options":{"temperature":0,"num_predict":1024},
        "messages":[
            {"role":"system","content":"Punctuate the transcript in its original language. Keep every word and its case. Fix mid-sentence periods caused by pauses. Output only the punctuated text."},
            {"role":"user","content":"Hi everyone are we ready"},
            {"role":"assistant","content":"Hi everyone, are we ready?"},
            {"role":"user","content":"We have a. new plan"},
            {"role":"assistant","content":"We have a new plan."},
            {"role":"user","content":text}
        ]
    });
    let data = post(
        &[
            "-H",
            "Content-Type: application/json",
            "--data-binary",
            "@-",
            &format!("http://127.0.0.1:{port}/api/chat"),
        ],
        body.to_string().as_bytes(),
        "8",
    )?;
    let proposed = data["message"]["content"]
        .as_str()
        .ok_or_else(|| io::Error::other("Missing local model response"))?
        .trim();
    Ok(if safe_format(text, proposed) {
        proposed
    } else {
        text
    }
    .to_owned())
}

#[cfg(test)]
#[path = "../tests/unit/providers.rs"]
mod tests;

fn decode(
    mut child: std::process::Child,
    bytes: Vec<u8>,
    limit: std::time::Duration,
) -> io::Result<String> {
    use std::{
        io::Read,
        thread,
        time::{Duration, Instant},
    };
    let mut input = child.stdin.take().unwrap();
    let mut output = child.stdout.take().unwrap();
    let write = thread::spawn(move || input.write_all(&bytes));
    let read = thread::spawn(move || {
        let mut text = String::new();
        output.read_to_string(&mut text)?;
        Ok::<_, io::Error>(text)
    });
    let start = Instant::now();
    loop {
        if let Some(exit) = child.try_wait()? {
            if !exit.success() {
                return Err(io::Error::other(
                    "Whisper failed. Retry model setup in Settings.",
                ));
            }
            break;
        }
        if start.elapsed() >= limit {
            let _ = child.kill();
            let _ = child.wait();
            return Err(io::Error::new(
                io::ErrorKind::TimedOut,
                "Whisper timed out. Try a smaller model.",
            ));
        }
        thread::sleep(Duration::from_millis(40));
    }
    write
        .join()
        .map_err(|_| io::Error::other("Whisper input failed"))??;
    let text = read
        .join()
        .map_err(|_| io::Error::other("Whisper output failed"))??;
    Ok(text
        .lines()
        .map(str::trim)
        .filter(|line| !line.is_empty())
        .collect::<Vec<_>>()
        .join(" "))
}
