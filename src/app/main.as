namespace RecordScrubber {
    namespace App {
        bool initialized = false;

        void Start() {
            if (initialized) return;
            Playback::interruptedUnlocks = Playback::ReadUnlockMarker();
            Playback::StartClock();
            initialized = true;
            log("Loaded " + pluginName, LogLevel::Debug, 10, "RecordScrubber::App::Start");
        }

        void Shutdown() {
            if (!initialized) return;
#if DEPENDENCY_GHOSTS_PP
            GhostsPlus::RestoreScrubber();
#endif
            Playback::StopClock();
            Playback::ResetRange();
            initialized = false;
        }

        void Update() {
            if (!initialized || Playback::unlocking) return;
            auto mode = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
            Playback::UpdateClock(mode);
            if (!S_Enabled) {
                if (Playback::durationMs > 0 || !Playback::choices.IsEmpty()) Playback::ResetRange();
                return;
            }
            Playback::UpdateRange(mode);
            Playback::UpdateCamera(mode);
            Playback::UpdateLoop(mode);
        }

        void RenderMenu() {
            if (initialized && UI::MenuItem(pluginName, "", S_Enabled)) S_Enabled = !S_Enabled;
        }

        CSmArenaRulesMode@ VisibleMode() {
            if (!initialized || !S_Enabled) return null;
            if (S_HideWithGame && !UI::IsGameUIVisible()) return null;
            if (S_HideWithOverlay && !UI::IsOverlayShown()) return null;

            auto mode = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
            return Playback::CanScrub(mode) ? mode : null;
        }

#if DEPENDENCY_GHOSTS_PP
        void HideGhostsPlusScrubber() {
            if (S_HideGhostsPlusScrubber &&
                Playback::durationMs > 0 &&
                Ui::trackOnScreen &&
                VisibleMode() !is null &&
                GhostsPlus::CanControl()
            ) GhostsPlus::HideScrubber();
        }
#endif

        void Render() {
            if (Playback::durationMs == 0 && Playback::choices.IsEmpty()) return;
            auto mode = VisibleMode();
            if (mode is null) return;

            float scale = Ui::guiScale;
            UI::PushFontSize(Ui::controlFontSize * scale);
            UI::PushStyleVar(
                UI::StyleVar::WindowPadding,
                UI::GetStyleVarVec2(UI::StyleVar::WindowPadding) * scale
            );
            UI::PushStyleVar(
                UI::StyleVar::ItemSpacing,
                UI::GetStyleVarVec2(UI::StyleVar::ItemSpacing) * scale
            );
            UI::PushStyleVar(
                UI::StyleVar::FramePadding,
                vec2(6, (Ui::controlSize - Ui::controlFontSize) * 0.5f) * scale
            );
            if (Playback::durationMs == 0) {
                Ui::ChooseRecording();
            } else {
                auto flags = UI::WindowFlags::NoTitleBar | UI::WindowFlags::NoResize
                    | UI::WindowFlags::NoMove | UI::WindowFlags::NoScrollbar | UI::WindowFlags::NoScrollWithMouse;
                Ui::TimelineLayout layout;
                Ui::PositionWindow(layout);
                UI::SetNextWindowBgAlpha(0.82f);
                if (UI::Begin(pluginName + "###record-scrubber", flags)) Ui::RenderTimeline(mode, layout);
                UI::End();
            }
            UI::PopStyleVar(3);
            UI::PopFontSize();
        }
    }
}
