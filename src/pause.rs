// TinyASR receives 20 ms frames. Keep short pauses and all audible frames.
// Count the original samples separately for usage and recording limits.
#[derive(Default)]
pub struct Pause {
    quiet: usize,
}
impl Pause {
    pub fn keep(&mut self, frame: &[f32]) -> bool {
        if frame.iter().any(|x| x.abs() > 0.0005) {
            self.quiet = 0;
            return true;
        }
        self.quiet += frame.len();
        self.quiet <= 4800
    }
}

#[cfg(test)]
#[path = "../tests/unit/pause.rs"]
mod tests;
