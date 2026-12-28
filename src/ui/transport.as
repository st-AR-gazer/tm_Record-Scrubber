namespace RecordScrubber {
    namespace Ui {
        const int speedWidth = 62;
        const int toggleWidth = 80;

        string SpeedLabel(float rate) {
            return tostring(rate) + "x";
        }

        const int[] jumpPresets = {300000, 60000, 30000, 10000, 5000, 1000, 500, 100};
        bool jumpMenuPaused = false;
        string jumpInput;

        string JumpLabel(int ms) {
            if (ms % 60000 == 0) return(ms / 60000) + " min";
            if (ms % 1000 == 0) return(ms / 1000) + " sec";
            return ms + " ms";
        }

        int ParseJump(const string &in input) {
            string text = input.Trim().ToLower();
            if (text.EndsWith("ms")) {
                string number = text.SubStr(0, text.Length - 2).Trim();
                if (!Regex::IsMatch(number, "^[0-9]{1,10}$")) return -1;
                int64 value = Text::ParseInt64(number);
                return value <= 0x7fffffff ? int(value) :-1;
            }
            bool minutes = text.EndsWith("min");
            if (text.Contains(":") && (minutes || text.EndsWith("s") || text.EndsWith("sec"))) return -1;
            if (minutes || text.EndsWith("sec")) {
                text = text.SubStr(0, text.Length - 3).Trim();
            } else if (text.EndsWith("s")) {
                text = text.SubStr(0, text.Length - 1).Trim();
            }
            if (text.StartsWith(".") || text.StartsWith(",")) text = "0" + text;
            int ms = ParseTimestamp(text);
            if (!minutes || ms < 0) return ms;
            return ms <= 0x7fffffff / 60 ? ms * 60 :-1;
        }

        void OpenJumpMenu(bool paused) {
            jumpMenuPaused = paused;
            jumpInput = JumpLabel(Playback::StepSize(paused));
            UI::OpenPopup("##jump-menu");
        }

        void SaveJump(int ms) {
            if (ms <= 0) return;
            if (jumpMenuPaused) {
                App::S_PausedJumpMs = ms;
            } else {
                App::S_PlayingJumpMs = ms;
            }
        }

        void RenderJumpMenu() {
            if (!UI::BeginPopup("##jump-menu")) return;
            int current = Playback::StepSize(jumpMenuPaused);
            UI::SeparatorText(jumpMenuPaused ? "Jump while paused" : "Jump while playing");
            for (uint i = 0; i < jumpPresets.Length; i++) {
                int ms = jumpPresets[i];
                if (UI::MenuItem(JumpLabel(ms), "", ms == current)) SaveJump(ms);
            }
            UI::Separator();
            UI::TextDisabled("Seconds, m:ss or ms");
            bool submitted = false;
            UI::SetNextItemWidth(128 * guiScale);
            auto flags = UI::InputTextFlags::AutoSelectAll | UI::InputTextFlags::EnterReturnsTrue;
            jumpInput = UI::InputText("##custom-jump", jumpInput, submitted, flags);
            int custom = ParseJump(jumpInput);
            UI::SameLine();
            UI::BeginDisabled(custom <= 0);
            bool apply = UI::Button("Set");
            UI::EndDisabled();
            if (custom <= 0) {
                UI::Text("Enter a positive duration.");
            } else if (submitted || apply) {
                SaveJump(custom);
                UI::CloseCurrentPopup();
            }
            UI::EndPopup();
        }

        void RenderStep(CSmArenaRulesMode@ mode, bool forward, bool paused) {
            string icon = forward ?
                (paused ? Icons::StepForward : Icons::Forward) :
                (paused ? Icons::StepBackward : Icons::Backward);
            if (IconButton(icon + (forward ? "###step-fwd" : "###step-back"))) Playback::Step(mode, forward);
            QueueClick(ClickAction::Jump, paused ? ClickAction::ResetPausedJump : ClickAction::ResetPlayingJump);
            if (UI::IsItemHovered()) {
                string hint = (forward ? "Forward " : "Back ") + JumpLabel(Playback::StepSize(paused));
                UI::SetTooltip(hint +
                               "\nRight-click to set the jump size for both directions.\nMiddle-click to reset " +
                               (paused ? "paused jumps to 10 ms." : "playing jumps to 5 seconds."));
            }
        }

        void RenderSpeed(CSmArenaRulesMode@ mode) {
            auto label = SpeedLabel(Playback::rate);
            if (UI::Button(label + "###speed", vec2(speedWidth, controlSize) * guiScale)) {
                int next = (Playback::speeds.Find(Playback::rate) + 1) % Playback::speeds.Length;
                Playback::SetSpeed(mode, Playback::speeds[next]);
            }
            if (UI::IsItemHovered()) UI::SetTooltip("Cycle playback speed. Right-click to choose a speed.\nMiddle-click to reset to 1x.");
            QueueClick(ClickAction::Speed, ClickAction::ResetSpeed);
            if (!UI::BeginPopup("##speed-menu")) return;
            for (uint i = 0; i < Playback::speeds.Length; i++) {
                float value = Playback::speeds[i];
                if (value == 4) UI::SeparatorText("Forward");
                if (value == -0.01f) UI::SeparatorText("Reverse");
                if (UI::MenuItem(SpeedLabel(value), "", value == Playback::rate)) Playback::SetSpeed(mode, value);
            }
            UI::EndPopup();
        }

        void ResetCamera(CSmArenaRulesMode@ mode) {
            if (!Playback::CanScrub(mode) || !Playback::HasSingleTarget()) return;
#if DEPENDENCY_GHOSTS_PP
            if (GhostsPlus::CanControl()) {
                auto view = GhostsPlus::Setting("S_SpecCamera", Meta::PluginSettingType::Enum);
                if (view !is null) view.Reset();
            }
#endif
            Playback::SetCamera(mode, false);
        }

        void RenderCamera(CSmArenaRulesMode@ mode, bool plus) {
            int camera = mode.UIManager.UIAll.SpectatorForceCameraType;
            bool player = camera != 0 && camera != 2;
            string icon = player ? Icons::Camera : (camera == 2 ? Icons::Arrows : Icons::VideoCamera);
            if (IconButton(icon + "###camera")) Playback::SetCamera(mode, player);
            if (UI::IsItemHovered()) UI::SetTooltip("Cycle spectator camera. Right-click to choose a view.\nMiddle-click to restore the default player camera.");
            QueueClick(ClickAction::Camera, ClickAction::ResetCamera);
            if (!UI::BeginPopup("##camera-menu")) return;
            UI::SeparatorText("Spectator camera");
            if (UI::MenuItem("Player", "", player)) Playback::SetCamera(mode, false);
            if (UI::MenuItem("Cinematic", "", camera == 0)) Playback::SetCamera(mode, true);
#if DEPENDENCY_GHOSTS_PP
            if (plus) {
                auto view = GhostsPlus::Setting("S_SpecCamera", Meta::PluginSettingType::Enum);
                if (view !is null) {
                    UI::SeparatorText("Ghosts++");
                    int previous = view.ReadEnum();
                    view.Render();
                    if (view.ReadEnum() != previous) Playback::SetCamera(mode, false);
                }
            }
#endif
            UI::EndPopup();
        }

        void GhostToolTooltip(bool enabled, const string &in hint) {
            if (!UI::IsItemHovered(UI::HoveredFlags::AllowWhenDisabled)) return;
            if (enabled) {
                UI::SetTooltip(hint);
                return;
            }
            string reason = GhostsPlus::UnavailableReason();
            UI::SetTooltip(reason.Length > 0 ? reason : "This Ghosts++ control is unavailable here.");
        }

        void RenderGhostTools(bool available) {
            if (ToolButton(Icons::Cogs + "###ghost-tools", available)) UI::OpenPopup("##ghosts-plus");
            GhostToolTooltip(
                available,
                "Ghosts++ controls"
            );
            UI::SameLine();
            bool canToggle = false;
#if DEPENDENCY_GHOSTS_PP
            canToggle = available && GhostsPlus::ScrubberSetting() !is null;
#endif
            string action = App::S_HideGhostsPlusScrubber ? "Show" : "Hide";
            if (ToolButton(
                action + " G++###toggle-ghosts-scrubber",
                canToggle,
                toggleWidth
            )) App::S_HideGhostsPlusScrubber = !App::S_HideGhostsPlusScrubber;
            if (canToggle) QueueClick(ClickAction::None, ClickAction::HideGhostsPlus);
            GhostToolTooltip(
                canToggle,
                action + " the Ghosts++ scrubber while Record Scrubber is visible.\nMiddle-click to hide it."
            );

#if DEPENDENCY_GHOSTS_PP
            if (!available || !UI::BeginPopup("##ghosts-plus")) return;
            auto window = GhostsPlus::Setting("S_ShowWindow", Meta::PluginSettingType::Bool);
            if (window !is null) {
                bool shown = window.ReadBool() && UI::IsOverlayShown();
                if (UI::MenuItem(shown ? "Hide Ghosts++ window" : "Open Ghosts++ window")) {
                    window.WriteBool(!shown);
                    if (!shown) UI::ShowOverlay();
                }
            }
            auto inputs = GhostsPlus::Setting("S_ShowInputsWhileSpectatingGhosts", Meta::PluginSettingType::Bool);
            if (inputs !is null &&
                UI::MenuItem("Show ghost inputs", "", inputs.ReadBool())) inputs.WriteBool(!inputs.ReadBool());
            auto overrideAlpha = GhostsPlus::Setting("S_SetGhostAlphaTo1", Meta::PluginSettingType::Bool);
            auto alpha = GhostsPlus::Setting("S_GhostOpacitySolo", Meta::PluginSettingType::Float);
            if (overrideAlpha !is null && alpha !is null) {
                UI::Separator();
                bool enabled = overrideAlpha.ReadBool();
                if (UI::Checkbox("Set solo ghost opacity", enabled) != enabled) overrideAlpha.WriteBool(!enabled);
                UI::BeginDisabled(!enabled);
                UI::SetNextItemWidth(180 * guiScale);
                float value = UI::SliderFloat("##opacity", alpha.ReadFloat(), 0, 1, "%.2f");
                if (value != alpha.ReadFloat()) alpha.WriteFloat(value);
                UI::EndDisabled();
            }
            UI::EndPopup();
#endif
        }
    }
}
