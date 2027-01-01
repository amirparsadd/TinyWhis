#[path = "../../../src/persian.rs"]
mod persian;
use std::sync::OnceLock;
use tinyasr::{Files, Models, Transcription, lid};

struct Engine {
    models: Models,
    detector: lid::Model,
}

impl Engine {
    fn load() -> Result<Self, &'static str> {
        // The linker places these in read-only pages. Android can reclaim them
        // without us extracting a second copy into app storage.
        let vad = include_bytes!("../../../vendor/upstream/models/silero_vad.onnx");
        let mut models = Models::load(Files {
            asr: include_bytes!("../../../vendor/upstream/models/en-fa.tzf"),
            vad,
        })?;
        models.set_threads(2);
        let mut detector = lid::Model::from_bytes(include_bytes!(
            "../../../vendor/upstream/models/tinylid.bin"
        ))?;
        detector.set_vad(vad)?;
        Ok(Self { models, detector })
    }

    fn decode(&self, pcm: &[i16], language: i32) -> Result<String, String> {
        let audio: Vec<_> = pcm.iter().map(|&s| f32::from(s) / 32768.).collect();
        let lang = match language {
            1 => "en".to_owned(),
            2 => "fa".to_owned(),
            _ => self
                .detector
                .detect(&audio, &self.models.langs())
                .map_or_else(|| "en".to_owned(), |(code, _)| code),
        };
        let mut pass = Transcription::new(&self.models, &lang, tinyasr::DEFAULT_BEAM)?;
        pass.push(&audio);
        pass.finish();
        let mut result = String::new();
        for word in pass.flatten() {
            if !result.is_empty()
                && !word.join
                && !result.ends_with('\n')
                && !word.text.starts_with('\n')
            {
                result.push(' ');
            }
            result.push_str(&word.text);
        }
        if lang == "fa" {
            result = persian::format(&result);
        }
        Ok(result)
    }
}

/// # Safety
/// JNI supplies non-overlapping arrays of the stated lengths for this call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn transcribe(
    input: *const i16,
    count: usize,
    language: i32,
    output: *mut u16,
    capacity: usize,
) -> i32 {
    static ENGINE: OnceLock<Result<Engine, &'static str>> = OnceLock::new();
    let Ok(engine) = ENGINE.get_or_init(Engine::load) else {
        return -1;
    };
    let pcm = unsafe { std::slice::from_raw_parts(input, count) };
    let Ok(text) = engine.decode(pcm, language) else {
        return -1;
    };
    let utf16: Vec<_> = text.encode_utf16().collect();
    if utf16.len() > capacity {
        return -1;
    }
    unsafe { std::ptr::copy_nonoverlapping(utf16.as_ptr(), output, utf16.len()) };
    utf16.len() as i32
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn phone_transcription() {
        let engine = Engine::load().unwrap();
        assert_eq!(engine.decode(&[0; 32000], 0).unwrap(), "");
        for (code, language, expected) in [("en", 1, "package"), ("fa", 2, "سلام")] {
            let wav = std::fs::read(format!("../../tests/audio/{code}.wav")).unwrap();
            let start = wav.windows(4).position(|w| w == b"data").unwrap() + 8;
            let pcm: Vec<_> = wav[start..]
                .as_chunks::<2>()
                .0
                .iter()
                .map(|pair| i16::from_le_bytes(*pair))
                .collect();
            for choice in [0, language] {
                let text = engine.decode(&pcm, choice).unwrap();
                println!("{code} {choice}: {text}");
                assert!(text.to_lowercase().contains(expected));
            }
        }
    }
}
