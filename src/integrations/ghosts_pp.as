#if DEPENDENCY_GHOSTS_PP
import bool IsGameVersionSafe_GhostsPP() from "Ghosts_PP";
import bool IsPlayerDriving() from "Ghosts_PP";
import bool IsTimerUnlocked(CSmArenaRulesMode@ ps) from "Ghosts_PP";
import void UnlockPlaygroundTimer(CSmArenaRulesMode@ ps) from "Ghosts_PP";
#endif

namespace RecordScrubber {
    namespace GhostsPlus {
        bool Enabled() {
            auto plugin = Meta::GetPluginFromID("ghosts-pp");
            return plugin !is null && plugin.Enabled;
        }

#if DEPENDENCY_GHOSTS_PP
        bool compatibilityFailed = false;
        bool unlockFailed = false;
        bool seekFailed = false;
        bool lookupFailed = false;
#endif

        string UnavailableReason() {
            if (!App::useGhostsPlus) return "Ghosts++ integration is off in General.";
            auto plugin = Meta::GetPluginFromID("ghosts-pp");
            if (plugin is null) return "Ghosts++ isn't installed.";
            if (!plugin.Enabled) return "Ghosts++ is disabled in Openplanet.";
#if DEPENDENCY_GHOSTS_PP
            if (!compatibilityFailed) {
                try {
                    if (IsGameVersionSafe_GhostsPP()) return "";
                    return "Ghosts++ hasn't verified this game version.";
                } catch {
                    compatibilityFailed = true;
                    warn("Ghosts++ compatibility check failed. " + getExceptionInfo());
                }
            }
            return "The Ghosts++ compatibility check failed. Reload Record Scrubber to retry.";
#else
            return "Ghosts++ couldn't load as a dependency. Check the Openplanet log.";
#endif
        }

        bool Ready() {
            return UnavailableReason().Length == 0;
        }

        bool CanControl() {
            return Ready() &&
                   GetApp().Editor is null &&
                   Playback::HasSingleTarget() &&
                   Permissions::ViewRecords() &&
                   Permissions::PlayRecords();
        }

        uint SpectatedId() {
#if DEPENDENCY_GHOSTS_PP
            if (!lookupFailed &&
                Ready() &&
                GetApp().Editor is null
            ) {
                try {
                    uint id = Ghosts_PP::GetSpectatingGhostInstanceId(GetApp());
                    if (id != 0x0ff00000) return id;
                } catch {
                    lookupFailed = true;
                    warn("Ghosts++ spectator lookup unavailable. " + getExceptionInfo());
                }
            }
#endif
            return Playback::noGhost;
        }

        bool TrySetStartTime(CSmArenaRulesMode@ mode, int startTime) {
#if DEPENDENCY_GHOSTS_PP
            if (!seekFailed && CanControl()) {
                try {
                    Ghosts_PP::Call_Ghosts_SetStartTime(mode, uint(startTime));
                    return true;
                } catch {
                    seekFailed = true;
                    warn("Ghosts++ start-time helper unavailable. Using the game clock. " + getExceptionInfo());
                }
            }
#endif
            return false;
        }

#if DEPENDENCY_GHOSTS_PP
        bool AllowsUnlock(CSmArenaRulesMode@ mode) {
            if (unlockFailed || !Ready()) return false;
            try {
                return !IsTimerUnlocked(mode) && !IsPlayerDriving();
            } catch {
                unlockFailed = true;
                warn("Ghosts++ unlock check failed. " + getExceptionInfo());
                return false;
            }
        }

        bool Unlock(CSmArenaRulesMode@ mode) {
            if (!AllowsUnlock(mode)) return false;
            try {
                UnlockPlaygroundTimer(mode);
                for (int i = 0; i < 3; i++) yield();
                return true;
            } catch {
                unlockFailed = true;
                warn("Ghosts++ unlock failed. " + getExceptionInfo());
                return false;
            }
        }

        Meta::PluginSetting@ Setting(const string &in name, Meta::PluginSettingType type) {
            auto plugin = Meta::GetPluginFromID("ghosts-pp");
            if (plugin is null || !plugin.Enabled) return null;
            auto setting = plugin.GetSetting(name);
            return setting !is null && setting.Type == type ? setting : null;
        }

        Meta::PluginSetting@ ScrubberSetting() {
            auto show = Setting("S_Scrubber", Meta::PluginSettingType::Bool);
            if (show !is null) return show;
            return Setting("S_YPosRel", Meta::PluginSettingType::Float);
        }

        const float offscreenY = 2.0f;
        Meta::PluginSetting@ hiddenScrubber;
        float savedScrubberY;

        void HideScrubber() {
            if (hiddenScrubber !is null) return;
            auto setting = ScrubberSetting();
            if (setting is null) return;
            if (setting.Type == Meta::PluginSettingType::Bool) {
                if (!setting.ReadBool()) return;
                setting.WriteBool(false);
            } else {
                savedScrubberY = setting.ReadFloat();
                if (savedScrubberY == offscreenY) return;
                setting.WriteFloat(offscreenY);
            }
            @hiddenScrubber = setting;
        }

        void RestoreScrubber() {
            if (hiddenScrubber is null) return;
            auto setting = hiddenScrubber;
            @hiddenScrubber = null;
            if (setting.Type == Meta::PluginSettingType::Bool) {
                if (!setting.ReadBool()) setting.WriteBool(true);
            } else if (setting.ReadFloat() == offscreenY) {
                setting.WriteFloat(savedScrubberY);
            }
        }
#endif
    }
}
