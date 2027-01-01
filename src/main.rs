mod commands;
mod corrections;
mod emoji;
mod format;
mod labels;
mod packs;
mod pause;
mod persian;
mod phone;
#[cfg(feature = "local-providers")]
mod providers;
mod spoken;
mod text;
use serde_json::json;
use std::{
    env, fs,
    io::{self, Read, Write},
    path::PathBuf,
};
use text::Dictionary;
use tinyasr::{Event, Models, Session, Word, lid};
fn render(words: &[Word]) -> String {
    let mut s = String::new();
    for w in words {
        if !s.is_empty() && !w.join && !s.ends_with('\n') && !w.text.starts_with('\n') {
            s.push(' ')
        }
        s.push_str(&w.text)
    }
    s
}
#[derive(Default)]
struct Transcript<'a> {
    literal: bool,
    dict: Option<&'a Dictionary>,
    terminal: bool,
    revise_english: bool,
    format_language: Option<String>,
    stable: Vec<Word>,
    draft: Vec<Word>,
}
impl Transcript<'_> {
    fn accept(&mut self, events: Vec<Event>, live: bool) {
        if events.is_empty() {
            return;
        }
        for event in events {
            match event {
                Event::Commit(w) => {
                    self.stable.extend(w);
                    self.draft.clear()
                }
                Event::Replace(w) => {
                    self.stable = w;
                    self.draft.clear()
                }
                Event::Partial { mut open, tail } => {
                    open.extend(tail);
                    self.draft = open
                }
                _ => (),
            }
        }
        if live {
            self.preview();
        }
    }
    fn preview(&self) {
        let mut words = self.stable.clone();
        words.extend_from_slice(&self.draft);
        let mut preview = render(&words);
        if self.literal {
            if !preview.is_empty() {
                println!("{}", json!({"partial":preview}));
            }
            return;
        }
        if self.terminal {
            preview = format::terminal(&preview);
        } else if self.revise_english {
            preview = format::english(&corrections::preview(&preview));
        }
        if !self.terminal {
            preview = phone::international(&preview);
        }
        if let Some(dict) = self.dict {
            preview = dict.apply(&preview);
        }
        if let Some(language) = &self.format_language {
            preview = emoji::expand_in(&preview, language);
            if language == "fa" {
                preview = persian::format(&preview);
            }
        }
        if !preview.is_empty() {
            println!("{}", json!({"partial":preview}));
            let _ = io::stdout().flush();
        }
    }
}
fn read_audio(input: &mut impl Read, buf: &mut Vec<f32>) -> io::Result<bool> {
    let mut bytes = [0u8; 1280];
    let mut n = 0;
    while n < bytes.len() {
        let size = input.read(&mut bytes[n..])?;
        if size == 0 {
            break;
        }
        n += size
    }
    if n % 4 != 0 {
        return Err(io::Error::other("Incomplete audio frame"));
    }
    buf.extend(
        bytes[..n]
            .as_chunks::<4>()
            .0
            .iter()
            .map(|b| f32::from_le_bytes(*b).clamp(-1., 1.)),
    );
    Ok(n > 0)
}
fn run() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<_> = env::args().skip(1).collect();
    if args.first().is_some_and(|s| s == "--verify-pack") {
        let [_, folder, name] = args.as_slice() else {
            return Err("Expected folder and pack".into());
        };
        let path = PathBuf::from(folder).join(name);
        packs::check(&path, folder.as_ref())?;
        return Ok(());
    }
    if args.first().is_some_and(|s| s == "--download") {
        let [_, dir, cache, code] = args.as_slice() else {
            return Err("Expected model paths and language".into());
        };
        let catalog: std::collections::BTreeMap<String, String> =
            serde_json::from_str(include_str!("packs.json"))?;
        let file = catalog.get(code).ok_or("Unknown language")?;
        packs::resolve(dir.as_ref(), cache.as_ref(), file)?;
        return Ok(());
    }
    let literal = args.iter().any(|a| a == "--verbatim");
    let dictionary = if literal {
        String::new()
    } else if let Some(file) = args.get(1) {
        fs::read_to_string(file)?
    } else {
        String::new()
    };
    let dict = Dictionary::parse(&dictionary).or_else(|e| {
        if args.first().is_some_and(|s| s == "--check") {
            return Err(e);
        }
        println!(
            "{}",
            json!({"warning":"Dictionary unavailable. Check your library."})
        );
        Dictionary::parse("")
    })?;
    if args.first().is_some_and(|s| s == "--check") {
        return Ok(());
    }
    let dir = PathBuf::from(args.first().ok_or("Pass a model directory")?);
    let vad = dir.join("silero_vad.onnx");
    let mut lid = lid::Model::from_bytes(&fs::read(dir.join("tinylid.bin"))?)?;
    lid.set_vad(&fs::read(&vad)?)?;
    lid.set_threads(4);
    let packs: std::collections::BTreeMap<String, String> =
        serde_json::from_str(include_str!("packs.json"))?;
    let candidates: Vec<_> = packs.keys().map(String::as_str).collect();
    let cache = PathBuf::from(args.get(1).map_or("dictionary.txt", String::as_str))
        .with_file_name("models");
    let bundled: Vec<_> = candidates
        .iter()
        .copied()
        .filter(|l| dir.join(&packs[*l]).is_file())
        .collect();
    let mut installed: Vec<_> = candidates
        .iter()
        .copied()
        .filter(|l| dir.join(&packs[*l]).is_file() || cache.join(&packs[*l]).is_file())
        .collect();
    let mut stdin = io::stdin().lock();
    let mut audio = Vec::new();

    if installed.is_empty() {
        return Err("Install a language pack before dictating".into());
    }
    let fixed = args
        .iter()
        .position(|a| a == "--language")
        .map(|i| {
            args.get(i + 1)
                .filter(|code| installed.contains(&code.as_str()))
                .ok_or("Selected language is not installed")
        })
        .transpose()?;
    #[cfg(feature = "local-providers")]
    let whisper = args.iter().any(|a| a == "--local-whisper");
    #[cfg(not(feature = "local-providers"))]
    let whisper = false;
    // Verify only packs detection actually selects. A failed pack can cover
    // several languages, so exclude them together and rerank the same audio.
    let usable =
        |file: &str| dir.join(file).is_file() || packs::check(&cache.join(file), &cache).is_ok();
    let mut detect = |audio: &[f32]| {
        while !installed.is_empty() {
            let choice = lid.detect(audio, &installed)?;
            let file = packs.get(&choice.0)?;
            if usable(file) {
                return Some(choice);
            }
            let before = installed.len();
            installed.retain(|code| &packs[*code] != file);
            if installed.len() == before {
                return None;
            }
        }
        None
    };
    let terminal = args.iter().any(|a| a == "--terminal");
    let cleanup = !literal;
    let mut selected = fixed.map(|code| (code.clone(), 1.0));
    if whisper {
        while read_audio(&mut stdin, &mut audio)? {
            if audio.len() > 16000 * 300 {
                return Err("Recording exceeds five minutes".into());
            }
        }
        selected = selected
            .or_else(|| detect(&audio))
            .or_else(|| Some(("und".to_string(), 0.0)));
    }
    let mut skipped = 0usize;
    while selected.is_none() && read_audio(&mut stdin, &mut audio)? {
        if audio.len() % 12800 == 0 {
            let choice = detect(&audio);
            if choice.as_ref().is_some_and(|(_, p)| {
                *p >= 0.85 || audio.len() >= 25600 && *p > 0.50 || audio.len() >= 38400
            }) {
                selected = choice;
            } else if audio.len() <= 25600
                && let Some((code, _)) = choice
                && let Some(file) = packs.get(&code)
                && let Some(path) = [dir.join(file), cache.join(file)]
                    .into_iter()
                    .find(|p| p.is_file())
                && let Ok(mut model) = Models::load_file(path, &vad)
            {
                // A short, provisional decode keeps the preview moving while language
                // detection listens for more context. Never use it as final output.
                model.set_threads(4);
                if let Ok(mut decoder) = Session::new(&model, &code, Default::default()) {
                    let mut early = Transcript {
                        literal,
                        dict: Some(&dict),
                        terminal,
                        revise_english: cleanup && code == "en",
                        format_language: (cleanup && !terminal).then(|| code.clone()),
                        ..Default::default()
                    };
                    for frame in audio.chunks(320) {
                        early.accept(decoder.push(frame), false);
                    }
                    early.preview();
                }
            } else if audio.len() >= 16000 * 30 {
                // Keep all possible speech. Only trim a leading stretch of digital silence.
                let leading = audio.iter().take_while(|x| **x == 0.0).count();
                let trim = leading.saturating_sub(16000) / 12800 * 12800;
                if trim > 0 {
                    skipped += trim;
                    audio.drain(..trim);
                } else if audio.len() == 16000 * 30 {
                    println!(
                        "{}",
                        json!({"warning":"Choose a spoken language if detection stalls."})
                    );
                }
                if skipped + audio.len() > 16000 * 301 {
                    return Err("Language not detected. Choose a spoken language.".into());
                }
            }
        }
    }
    let detected = selected.or_else(|| detect(&audio));
    let rescued = detected.is_none();
    // A whisper can miss Silero's onset threshold. On release require independent
    // language evidence from the original clip, without dictionary prompting.
    let Some((mut lang, mut confidence)) = detected.or_else(|| {
        if terminal
            || !(8000..=192000).contains(&audio.len())
            || !audio.iter().any(|x| x.abs() > 0.0001)
        {
            return None;
        }
        let probs = lid.predict_parallel(&audio, lid::Mode::Fast);
        let (code, score) = lid.top(&probs, 1).into_iter().next()?;
        (score >= 0.80 && installed.contains(&code) && usable(&packs[code]))
            .then(|| (code.to_owned(), score))
    }) else {
        println!("{}", json!({"final":""}));
        return Ok(());
    };
    println!("{}", json!({"language":lang}));
    #[cfg(feature = "local-providers")]
    let speech_settings;
    let mut bilingual = None;
    let (raw, samples, model) = if whisper {
        #[cfg(feature = "local-providers")]
        {
            speech_settings = providers::settings("WHISPER", "whisper-1", 8080)?;
            let (model, port) = &speech_settings;
            (
                providers::whisper(&audio, fixed.map(|code| code.as_str()), model, *port)?,
                audio.len(),
                model.as_str(),
            )
        }
        #[cfg(not(feature = "local-providers"))]
        unreachable!()
    } else {
        let file = packs.get(&lang).ok_or("Unsupported language variant")?;
        // Dictation must never call the downloader, even if a pack disappears mid-session.
        let path = [dir.join(file), cache.join(file)]
            .into_iter()
            .find(|p| p.is_file())
            .ok_or("Language pack missing. Download it from Languages.")?;
        packs::check(&path, &cache)?;
        let mut models = Models::load_file(path, &vad)?;
        models.set_threads(4);
        models.set_para_file(Some(&vad.with_file_name("tinypar.tpar")))?;
        let mut session = Session::new(&models, &lang, Default::default())?;
        let mut hints = dict.hints.iter().map(String::as_str).collect::<Vec<_>>();
        if cleanup && lang == "en" {
            hints.extend(["quotation mark", "question mark", "exclamation mark"]);
            if terminal {
                hints.extend(["PWD", "P.W.D."]);
            } else {
                hints.extend(["new line", "new paragraph"]);
            }
        }
        if !rescued {
            session.set_context_phrases(&hints, 1.3);
        }
        let mut transcript = Transcript {
            literal,
            dict: Some(&dict),
            terminal,
            revise_english: cleanup && lang == "en",
            format_language: (cleanup && !terminal).then(|| lang.clone()),
            ..Default::default()
        };
        // Fixed-language sessions bypass the language detector's initial read.
        if fixed.is_some() {
            read_audio(&mut stdin, &mut audio)?;
        }
        let mut samples = audio.len();
        let mut retry = audio[..audio.len().min(16000 * 12)].to_vec();
        let mut pause = pause::Pause::default();
        // Give the voice detector two 40 ms frames of baseline when speech
        // starts immediately. Keep synthetic padding out of usage totals.
        if cleanup && pause::Pause::audible(&audio[..audio.len().min(320)]) {
            transcript.accept(session.push(&[0.0; 1280]), false);
        }
        for frame in audio.chunks(320) {
            if cleanup && !pause.keep(frame) {
                continue;
            }
            transcript.accept(session.push(frame), false)
        }
        transcript.preview();
        audio.clear();
        while read_audio(&mut stdin, &mut audio)? {
            samples += audio.len();
            if samples <= 16000 * 12 {
                retry.extend_from_slice(&audio)
            }
            if !cleanup || pause.keep(&audio) {
                transcript.accept(session.push(&audio), true);
            }
            audio.clear()
        }
        // Give the endpoint detector a pause even if release lands on the final syllable.
        for _ in 0..if samples > 16000 * 15 { 80 } else { 0 } {
            transcript.accept(session.push(&[0.0; 320]), false);
        }
        transcript.accept(session.finish(), false);
        // If a short utterance yielded no words, retry with a bundled language.
        if fixed.is_none()
            && !rescued
            && transcript.stable.is_empty()
            && samples <= 16000 * 12
            && !bundled.contains(&lang.as_str())
            && let Some((code, score)) = lid.detect(&retry, &bundled)
            && let Some(pack) = packs.get(&code)
        {
            let mut fallback = Models::load_file(vad.with_file_name(pack), &vad)?;
            fallback.set_threads(4);
            let mut decoder = Session::new(&fallback, &code, Default::default())?;
            decoder.set_context_phrases(
                &dict.hints.iter().map(String::as_str).collect::<Vec<_>>(),
                1.3,
            );
            transcript.accept(decoder.push(&retry), false);
            transcript.accept(decoder.finish(), false);
            lang = code;
            confidence = score;
        }
        let mut rendered = render(&transcript.stable);
        if fixed.is_none()
            && !terminal
            && samples <= 16000 * 12
            && matches!(lang.as_str(), "en" | "fa")
            && let Some(split) = pause::boundary(&retry)
            && let Some((first, a)) = lid.detect(&retry[..split], &bundled)
            && let Some((second, b)) = lid.detect(&retry[split..], &bundled)
            && first == lang
            && second != first
            && a >= 0.15
            && b >= 0.15
            && packs[&second] == *file
        {
            let clause = |code: &str, clip: &[f32]| -> Option<String> {
                let mut decoder = Session::new(&models, code, Default::default()).ok()?;
                let mut part = Transcript::default();
                part.accept(decoder.push(&[0.0; 1280]), false);
                for frame in clip.chunks(320) {
                    part.accept(decoder.push(frame), false);
                }
                part.accept(decoder.finish(), false);
                let text = render(&part.stable);
                (!text.is_empty()).then_some(text)
            };
            if let (Some(left), Some(right)) = (
                clause(&first, &retry[..split]),
                clause(&second, &retry[split..]),
            ) {
                rendered = format!("{left} {right}");
                if !literal {
                    bilingual = Some(if first == "fa" {
                        format!("{} {right}", persian::format(&left))
                    } else {
                        format!("{left} {}", persian::format(&right))
                    });
                }
            }
        }
        (rendered, samples, packs[&lang].as_str())
    };
    if literal || bilingual.is_some() {
        println!(
            "{}",
            json!({"final":bilingual.as_deref().unwrap_or(&raw),"raw":raw,"seconds":(samples+skipped) as f64/16000.0,"model":model,"language":lang,"score":confidence,"review":false})
        );
        return Ok(());
    }
    let cleaned = text::clean(&raw, &lang, &dict);
    let cleaned = if terminal {
        format::terminal(&raw)
    } else if cleanup && lang == "en" {
        format::english(&cleaned)
    } else {
        cleaned
    };
    let mut result = if terminal {
        dict.apply(&cleaned)
    } else {
        dict.apply(&format::layout(&phone::international(&cleaned), &lang))
    };
    let mut expanded_snippet = false;
    if !terminal
        && !result.is_empty()
        && let Some(file) = args.get(1)
    {
        let path = PathBuf::from(file).with_file_name("snippets.json");
        if path.exists() {
            let expansions: std::collections::BTreeMap<String, String> = fs::read(path)
                .ok()
                .and_then(|b| serde_json::from_slice(&b).ok())
                .unwrap_or_else(|| {
                    println!(
                        "{}",
                        json!({"warning":"Snippets unavailable. Check your library."})
                    );
                    Default::default()
                });
            let spoken = result.trim().to_lowercase();
            let key = spoken.trim_end_matches(['.', '!', '?', '؟', '。']);
            let mut candidates = expansions.iter().filter(|(k, _)| {
                k.trim_end_matches(['.', '!', '?', '؟', '。'])
                    .to_lowercase()
                    == key
            });
            // Older libraries can contain two triggers differing only by punctuation.
            // Prefer a literal match and leave ambiguous speech unchanged.
            let exact = expansions.iter().find(|(k, _)| k.to_lowercase() == spoken);
            let matched = exact.or_else(|| {
                let first = candidates.next()?;
                candidates.next().is_none().then_some(first)
            });
            if let Some((_, replacement)) = matched {
                result = replacement.clone();
                expanded_snippet = true;
            }
        }
    }
    if !terminal && cleanup && !expanded_snippet {
        result = emoji::expand_in(&result, &lang);
        if lang == "fa" {
            result = persian::format(&result);
        }
    }
    #[cfg(feature = "local-providers")]
    if !terminal
        && !expanded_snippet
        && !result.is_empty()
        && args.iter().any(|a| a == "--local-ollama")
    {
        match providers::punctuate(&result) {
            Ok(text) => result = text,
            Err(_) => println!(
                "{}",
                json!({"warning":"Ollama unavailable. Used built-in formatting."})
            ),
        }
    }
    println!(
        "{}",
        json!({"final":result,"raw":raw,"seconds":(samples+skipped) as f64/16000.0,"model":model,"language":lang,"score":confidence,"review":false})
    );
    Ok(())
}
fn main() {
    if let Err(e) = run() {
        if !env::args().any(|a| a == "--check") {
            println!("{}", json!({"error":e.to_string()}));
        }
        eprintln!("{e}");
        std::process::exit(1)
    }
}
