namespace RecordScrubber {
    namespace App {
        [Setting category="General" hidden name="Show scrubber while spectating"]
        bool S_Enabled = true;
        [Setting category="General" hidden name="Hide with game UI"]
        bool S_HideWithGame = true;
        [Setting category="General" hidden name="Hide with Openplanet UI"]
        bool S_HideWithOverlay = false;
        [Setting hidden]
        bool S_UseGhostsPlus = true;
        [Setting hidden]
        bool S_HideGhostsPlusScrubber = true;
        [Setting category="General" hidden name="GUI scale (%)" min=75 max=200]
        int S_GuiScalePercent = 100;
        [Setting category="General" hidden name="Scroll step (ms)" min=1 max=5000]
        int S_WheelStepMs = 250;
        [Setting hidden name="Jump while playing (ms)"]
        int S_PlayingJumpMs = 5000;
        [Setting hidden name="Jump while paused (ms)"]
        int S_PausedJumpMs = 10;
        [Setting category="General" hidden name="Allow read-only Dev offsets"]
        bool S_AllowMemoryFallback = true;
        [Setting hidden]
        bool S_DefaultView = true;
        [Setting hidden]
        vec3 S_HomeView = vec3(0);
        [Setting hidden name="Timeline width"]
        int S_TimelineWidth = 330;
    }
}
