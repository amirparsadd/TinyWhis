// TinyASR receives 20 ms frames. Keep short pauses and all audible frames.
// Count the original samples separately for usage and recording limits.
#[derive(Default)]
pub struct Pause {
    quiet: usize,
}
impl Pause {
    pub fn audible(frame: &[f32]) -> bool {
        frame.iter().any(|x| x.abs() > 0.0005)
    }

    pub fn keep(&mut self, frame: &[f32]) -> bool {
        if Self::audible(frame) {
            self.quiet = 0;
            return true;
        }
        self.quiet += frame.len();
        self.quiet <= 4800
    }
}

// A clear boundary between two short clauses gives the detector a second
// chance to identify a switch between the two built-in languages.
pub fn boundary(audio: &[f32]) -> Option<usize> {
    let mut silent = 0;
    let mut best = 0;
    let mut midpoint = None;
    for (i, frame) in audio.chunks(320).enumerate() {
        if Pause::audible(frame) {
            if silent >= 20 && silent > best && i - silent >= 50 && i * 320 + 16000 <= audio.len() {
                best = silent;
                midpoint = Some((i - silent / 2) * 320);
            }
            silent = 0;
        } else {
            silent += 1;
        }
    }
    midpoint
}

#[cfg(test)]
#[path = "../tests/unit/pause.rs"]
mod tests;
