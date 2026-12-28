namespace RecordScrubber {
    namespace App {
        bool openControls = false;

        void Control(const string &in input, const string &in action) {
            UI::TableNextRow();
            UI::TableNextColumn();
            UI::TextWrapped(input);
            UI::TableNextColumn();
            UI::TextWrapped(action);
        }

        bool BeginControls(const string &in title) {
            UI::SeparatorText(title);
            float inputWidth = Math::Min(165.0f, UI::GetContentRegionAvail().x * 0.35f);
            if (!UI::BeginTable("##controls-" + title, 2, UI::TableFlags::RowBg)) return false;
            UI::TableSetupColumn("Input", UI::TableColumnFlags::WidthFixed, inputWidth);
            UI::TableSetupColumn("Action", UI::TableColumnFlags::WidthStretch);
            return true;
        }

        void RenderControls() {
            if (BeginControls("Buttons and timer")) {
                Control(
                    "0:04.230  Current time",
                    "Click the current time below the timeline and type a time like 1:23.456 or a checkpoint like c45 or cp45. Press Enter to jump or Escape to cancel. Right-click the timer to restart the run or the current loop. Jumping outside a loop ends it."
                );
                Control(
                    Icons::Question + "  Help",
                    "Opens this Controls tab in Record Scrubber settings."
                );
                Control(
                    "1x  Playback speed",
                    "Click to cycle speeds. Right-click to choose a forward or reverse speed. Middle-click to reset to 1x."
                );
                Control(
                    Icons::Camera + "  Camera",
                    "Click to switch between player and cinematic views. Right-click to choose a view or set the Ghosts++ player camera when available. Middle-click to restore the default player camera and clear the Ghosts++ camera override."
                );
                Control(
                    Icons::Play + " / " + Icons::Pause + "  Play or pause",
                    "Click to pause or resume at the selected speed. The game clock holds the current time, so the car can still move slightly between frames."
                );
                Control(
                    Icons::Backward + " / " + Icons::Forward + "  Skip",
                    "Jump " +
                    Ui::JumpLabel(Playback::StepSize(false)) +
                    " while playing or " +
                    Ui::JumpLabel(Playback::StepSize(true)) +
                    " while paused. Right-click either arrow to pick a preset or enter a time like 1.25 or 250 ms. Middle-click either arrow to reset both directions for the current state only. The defaults are 5 seconds while playing and 10 ms while paused."
                );
                Control(
                    Icons::Cogs + "  Ghosts++",
                    "Open the Ghosts++ window, show ghost inputs or adjust solo ghost opacity. These controls change your Ghosts++ settings."
                );
                Control(
                    "Hide G++ / Show G++",
                    "Hide or show the Ghosts++ scrubber while Record Scrubber is visible. Middle-click to hide it. This also updates the checkbox in General."
                );
                Control(
                    Icons::Home + "  Home",
                    "Click to bring the scrubber back to its saved position and width, or right-click to make the current layout your new home. Middle-click to reset all Record Scrubber settings, including the saved home and both jump sizes."
                );
                Control(
                    "|||  Resize grip",
                    "Drag the grip to resize the scrubber, and if you run out of screen, keep holding it at the edge. A double-click brings back your saved width without moving the window."
                );
                UI::EndTable();
            }
            if (BeginControls("Moving the window")) {
                Control(
                    "Middle + right",
                    "Hold both buttons and drag from anywhere on the scrubber, even right on top of a button."
                );
                Control(
                    "Left-drag",
                    "Drag the total time, the empty space on either side of the timer or the window padding to move the scrubber. Hover over the total time to see whose ghost you are watching."
                );
                UI::EndTable();
            }
            if (BeginControls("Timeline")) {
                Control(
                    "Click or drag",
                    "Click or drag anywhere in white. Hold Shift while dragging for finer control. Drag into yellow to let Ghosts++ advance the map clock. Hover over red to find out why a section is unavailable."
                );
                Control(
                    "Click a yellow marker",
                    "Takes you straight to that checkpoint so you don't have to guess where it is."
                );
                Control(
                    "Scroll",
                    "Each notch moves you " +
                    S_WheelStepMs +
                    " ms, and you can tweak that in General if it feels too slow or too fast."
                );
                Control(
                    "Right-click",
                    "Works just like the play/pause button, so you can keep your mouse on the timeline."
                );
                Control(
                    "Hold Ctrl",
                    "Hold Ctrl to zoom in, then hover near either end to scroll along the timeline. The same trick works while you're looping a section."
                );
                Control(
                    "Middle-click",
                    "Middle-click to zoom in and loop the section under your mouse, replacing any previous loop. If there are no checkpoints, you get a short loop around where you clicked."
                );
                Control(
                    "Middle-drag",
                    "Want to loop just one corner? Hold the middle mouse button and drag over the bit you want to watch again."
                );
                Control(
                    "Double-click",
                    "Double-click the bar to stop looping and see the whole run again."
                );
                UI::EndTable();
            }
        }

        void RenderGhostsPlusSettings() {
            UI::SeparatorText("Ghosts++");
            S_UseGhostsPlus = UI::Checkbox("Enable Ghosts++ integration", S_UseGhostsPlus);
            string reason = GhostsPlus::UnavailableReason();
            if (reason.Length > 0) {
                UI::TextWrapped(reason + " Native scrubbing is still available.");
                return;
            }

            UI::TextWrapped("Ghosts++ has verified this game version. Record Scrubber uses the game clock for playback.");
#if DEPENDENCY_GHOSTS_PP
            if (GhostsPlus::unlockFailed) UI::TextWrapped(Playback::UnlockStatus(false));
            if (GhostsPlus::ScrubberSetting() is null) return;
            S_HideGhostsPlusScrubber = UI::Checkbox(
                "Hide Ghosts++ scrubber while Record Scrubber is visible",
                S_HideGhostsPlusScrubber
            );
            UI::SetItemTooltip("Temporarily hides the Ghosts++ bar while this timeline is on screen.");
#endif
        }

        void RenderGeneral() {
            auto settings = Meta::ExecutingPlugin().GetSettings();
            for (uint i = 0; i < settings.Length; i++) {
                if (settings[i].Category == "General") settings[i].Render();
            }
            S_AllowMemoryFallback = UI::Checkbox(
                "Detect ghost and playback time using read-only Dev offsets",
                S_AllowMemoryFallback
            );
            UI::SetItemTooltip("With this off, if Record Scrubber loads mid-run you may need to\n" +
                               "pick the ghost and click the timeline to sync playback.");
            RenderGhostsPlusSettings();
        }

        void ResetAllSettings() {
            auto settings = Meta::ExecutingPlugin().GetSettings();
            for (uint i = 0; i < settings.Length; i++) settings[i].Reset();
        }

        void RenderReset() {
            if (UI::Button("Restore original home view")) {
                S_HomeView = vec3(0);
                S_DefaultView = true;
            }
            UI::Separator();
            if (UI::Button("Reset all settings")) ResetAllSettings();
        }
    }
}

// bit annoying but sometimes we just gotta work around op limitations xdd
[SettingsTab name="Record Scrubber" icon="Cog"]
void RenderRecordScrubberSettings() {
    if (!UI::BeginTabBar("##record-scrubber-settings")) return;
    if (UI::BeginTabItem(Icons::Cog + " General")) {
        RecordScrubber::App::RenderGeneral();
        UI::EndTabItem();
    }
    int flags = RecordScrubber::App::openControls ? UI::TabItemFlags::SetSelected : UI::TabItemFlags::None;
    if (UI::BeginTabItem(Icons::Question + " Controls", flags)) {
        if (RecordScrubber::App::openControls) {
            RecordScrubber::App::openControls = false;
            UI::SetScrollY(0);
        }
        RecordScrubber::App::RenderControls();
        UI::EndTabItem();
    }
    if (UI::BeginTabItem(Icons::Undo + " Reset")) {
        RecordScrubber::App::RenderReset();
        UI::EndTabItem();
    }
    if (UI::BeginTabItem(Icons::ListAlt + " Logging")) {
        logging::RenderSettingsUI("record-scrubber-logging");
        UI::EndTabItem();
    }
    UI::EndTabBar();
}
