namespace RecordScrubber {
    namespace Playback {
        const float[] speeds = {4, 2, 1, 0.7f, 0.5f, 0.3f, 0.1f, 0.01f, -0.01f, -0.1f, -0.5f, -1, -2, -4};
        float rate = 1;
        double rateMs = -1;

        void SetSpeed(CSmArenaRulesMode@ mode, float next) {
            if (unlocking ||
                !CanScrub(mode) ||
                speeds.Find(next) < 0 ||
                rate == next
            ) return;
            int at = Position(int(mode.Now));
            if (at < 0) return;
            rate = next;
            Scrub(mode, at);
        }

        int StepSize(bool paused) {
            if (paused) return App::S_PausedJumpMs > 0 ? App::S_PausedJumpMs : 10;
            return App::S_PlayingJumpMs > 0 ? App::S_PlayingJumpMs : 5000;
        }

        void Step(CSmArenaRulesMode@ mode, bool forward) {
            int at = Position(int(mode.Now));
            if (unlocking || at < 0) return;
            int delta = StepSize(pausedMs >= 0) * (forward ? 1 :-1);
            int target = int(Math::Clamp(int64(at) + delta, int64(0), int64(ScrubLimit(mode))));
            Scrub(mode, target);
        }

        void AdvanceSpeed(CSmArenaRulesMode@ mode) {
            double next = rateMs + double(mode.Now - lastNow) * rate;
            int first = loopStartMs;
            int end = loopSpanMs > 0 ? loopEndMs : durationMs;
            if (end == durationMs) end -= Math::Min(finishLeadMs, (end - first) / 4);
            if (end <= first) return;
            if (next < first &&
                loopSpanMs == 0 &&
                rate < 0
            ) {
                pausedMs = 0;
                rate = 1;
                next = 0;
            } else if (next >= end || next < first) {
                int span = end - first;
                next -= Math::Floor((next - first) / span) * span;
            }
            if (next > ScrubLimit(mode)) next = ScrubLimit(mode);
            Scrub(mode, int(next), next);
        }
    }
}
