namespace RecordScrubber {
    namespace Ui {
        const float edgeFraction = 0.05f;
        const int minWidth = 120;
        const int gripWidth = 16;
        const int screenMargin = 7;
        const int defaultWidth = 1074;
        const int controlSize = 28;
        const int controlFontSize = 16;
        const int trackHeight = 16;
        const int trackHitHeight = controlSize;
        float menuHeight = 0;
        const int minVisible = 80;
        const float rulerFontSize = 11;
        vec2 windowPos;
        vec2 windowSize;
        vec2 moveOffset;
        const uint chordGraceMs = 75;
        enum MoveMode {
            None, Left, Middle, Right, MiddleRight
        }
        uint64 releaseAt = 0;
        vec2 releasePos;
        enum ClickAction {
            None, Pause, Restart, SaveHome, Jump, Speed, Camera,
            ResetSpeed, ResetCamera, ResetPlayingJump, ResetPausedJump, HideGhostsPlus, ResetAll
        }
        MoveMode moveMode = MoveMode::None;
        ClickAction pendingClick = ClickAction::None;
        float resizeX = 0;
        float resizeWidth = 0;
        uint64 resizeAt = 0;
        uint visibleRange = 0;
        bool trackOnScreen = false;
        bool scrubbing = false;
        float scrubStartX = 0;
        float fineStartX = 0;
        bool ctrlZoomDismissed = false;
        double zoomStartMs = -1;
        uint64 lastZoomAt = 0;

        float get_guiScale() {
            return Math::Clamp(App::S_GuiScalePercent, 75, 200) / 100.0f;
        }

        float get_pixelScale() {
            return UI::GetScale() * guiScale;
        }

        void ChooseRecording() {
            auto flags = UI::WindowFlags::AlwaysAutoResize | UI::WindowFlags::NoTitleBar;
            if (UI::Begin(pluginName + "###record-scrubber-choice", flags)) {
                UI::SetNextItemWidth(250 * guiScale);
                if (UI::BeginCombo("##recording", "Choose the spectated ghost")) {
                    for (uint i = 0; i < Playback::choices.Length; i++) {
                        auto choice = Playback::choices[i];
                        string label = choice.name + "  " + Time::Format(choice.duration);
                        if (UI::Selectable(label + "##ghost-" + choice.id, false)) {
                            @Playback::preferred = choice;
                            Playback::nextRefreshAt = 0;
                        }
                    }
                    UI::EndCombo();
                }
            }
            UI::End();
        }

        bool IconButton(const string &in label) {
            UI::PushStyleVar(UI::StyleVar::FramePadding, vec2(0));
            UI::PushStyleVar(UI::StyleVar::ButtonTextAlign, vec2(0.5f, 0.59f));
            bool clicked = UI::Button(label, vec2(controlSize * guiScale));
            UI::PopStyleVar(2);
            return clicked;
        }

        bool ToolButton(const string &in label, bool enabled, int width = 0) {
            if (!enabled) UI::PushStyleColor(UI::Col::Button, vec4(0.45f, 0.45f, 0.45f, 0.75f));
            UI::BeginDisabled(!enabled);
            bool clicked = width == 0 ? IconButton(label) : UI::Button(label, vec2(width, controlSize) * guiScale);
            UI::EndDisabled();
            if (!enabled) UI::PopStyleColor();
            return clicked;
        }

        class TimelineLayout {
            vec2 padding = UI::GetStyleVarVec2(UI::StyleVar::WindowPadding);
            vec2 spacing = UI::GetStyleVarVec2(UI::StyleVar::ItemSpacing);
            bool plus = GhostsPlus::CanControl();
            float timerWidth;
            string totalLabel;
            float totalWidth;
            float leftWidth;
            float rightWidth;
            float outsideTrack;
            int minTrackWidth;
            float rowsHeight;

            TimelineLayout() {
                float scale = pixelScale;
                rowsHeight = 2 * controlSize * scale + spacing.y;
                outsideTrack = 2 * padding.x + gripWidth * scale + spacing.x;
                string duration = Time::Format(Playback::durationMs);
                timerWidth = Math::Max(68 * scale, UI::MeasureString(duration).x + 12 * scale);
                totalLabel = (editingTime ? "  /  " : "/  ") +
                             (Playback::loopSpanMs > 0 ? Icons::Refresh + " " : "") +
                             duration;
                totalWidth = UI::MeasureString(totalLabel).x;
                leftWidth = (5 * controlSize + speedWidth) * scale + 5 * spacing.x;
                rightWidth = (2 * controlSize + toggleWidth) * scale + 2 * spacing.x;
                float maxTotalWidth = UI::MeasureString("  /  " + Icons::Refresh + " " + duration).x;
                float bottomWidth = leftWidth + timerWidth + maxTotalWidth + rightWidth + 2 * spacing.x;
                minTrackWidth = Math::Max(minWidth, int(Math::Ceil(bottomWidth / scale)));
            }

            int TrackWidth(float width) const {
                return Math::Max(minTrackWidth, int(Math::Round((width - outsideTrack) / pixelScale)));
            }

            float WindowWidth(int width) const {
                return outsideTrack + Math::Max(minTrackWidth, width) * pixelScale;
            }

            int WindowHeight() const {
                return int(Math::Ceil(rowsHeight + 2 * padding.y));
            }
        }

        void RenderTimeline(CSmArenaRulesMode@ mode, const TimelineLayout &in layout) {
            if (visibleRange != Playback::rangeVersion) {
                visibleRange = Playback::rangeVersion;
                @selection = null;
                zoomStartMs = Playback::loopSpanMs > 0 ? Playback::loopStartMs :-1;
                editingTime = false;
                scrubbing = false;
                moveMode = MoveMode::None;
                pendingClick = ClickAction::None;
            }
            bool firstDraw = windowSize.x <= 0;
            windowPos = UI::GetWindowPos();
            windowSize = UI::GetWindowSize();
            if (firstDraw && !App::S_DefaultView) {
                bool singleRow = Math::Abs(windowSize.y - 2 * layout.padding.y - controlSize * pixelScale) <= 2;
                bool sameHeight = Math::Abs(windowSize.y - layout.WindowHeight()) <= 2;
                if (singleRow ||
                    (sameHeight &&
                     Math::Abs(windowSize.x -
                               layout.WindowWidth(App::S_TimelineWidth)) > 2)) App::S_TimelineWidth = layout.TrackWidth(windowSize.x);
                if (singleRow) windowPos.y -= layout.WindowHeight() - windowSize.y;
                if (singleRow || windowSize.x < layout.WindowWidth(minWidth)) return;
            }
            UpdateMoveGesture(mode, layout);
            int positionMs = Playback::Position(int(mode.Now));
            vec2 origin = UI::GetCursorScreenPos();
            float gripX = windowPos.x + windowSize.x - layout.padding.x - gripWidth * pixelScale;
            float rowEnd = gripX - layout.spacing.x;
            float bottomY = origin.y + controlSize * pixelScale + layout.spacing.y;
            RenderTrack(mode, positionMs, (rowEnd - origin.x) / pixelScale);
            UI::SetCursorScreenPos(vec2(origin.x, bottomY));
            RenderPlaybackButtons(mode, positionMs, layout.plus);
            float rightStart = rowEnd - layout.rightWidth;
            float firstX = origin.x + layout.leftWidth + layout.spacing.x;
            float endX = rightStart - layout.spacing.x;
            float available = endX - firstX - layout.totalWidth;
            float desired = editingTime ? Math::Max(layout.timerWidth, 108 * pixelScale) : layout.timerWidth;
            float timerWidth = Math::Min(desired, Math::Max(1.0f, available));
            float pairWidth = timerWidth + layout.totalWidth;
            float lastX = Math::Max(firstX, endX - pairWidth);
            float timerX = Math::Clamp((origin.x + rowEnd - pairWidth) * 0.5f, firstX, lastX);
            UI::SetCursorScreenPos(vec2(timerX, bottomY));
            RenderTimestamp(mode, positionMs, timerWidth / UI::GetScale());
            bool onTimer = UI::IsItemHovered() || UI::IsItemActive();
            UI::SameLine(0, 0);
            UI::PushStyleColor(UI::Col::Text, vec4(0.82f, 0.88f, 0.96f, 1));
            UI::Text(layout.totalLabel);
            UI::PopStyleColor();
            if (UI::IsItemHovered()) UI::SetTooltip(Playback::current.name);

            UI::SetCursorScreenPos(vec2(rightStart, bottomY));
            RenderGhostTools(layout.plus && !Playback::unlocking);
            UI::SameLine();
            RenderHome();
            RenderGrip(layout, vec2(gripX, origin.y));
            RenderUnlock(mode);

            if (moveMode == MoveMode::MiddleRight) {
                UI::SetMouseCursor(UI::MouseCursor::ResizeAll);
                return;
            }
            if (!UI::IsMouseClicked(UI::MouseButton::Left) || !UI::IsWindowFocused()) return;
            vec2 mouse = UI::GetMousePos();
            vec2 offset = mouse - windowPos;
            if (offset.x < 0 ||
                offset.x >= windowSize.x ||
                offset.y < 0 ||
                offset.y >= windowSize.y
            ) return;

            if (mouse.x >= gripX) return;
            bool padding = mouse.y < origin.y || mouse.y >= origin.y + layout.rowsHeight || mouse.x < origin.x;
            bool rowGap = mouse.y >= origin.y + controlSize * pixelScale && mouse.y < bottomY;
            bool betweenButtons = mouse.y >= bottomY && mouse.x >= origin.x + layout.leftWidth && mouse.x < rightStart;
            if (padding ||
                rowGap ||
                (betweenButtons && !onTimer)
            ) {
                App::S_TimelineWidth = layout.TrackWidth(windowSize.x);
                moveMode = MoveMode::Left;
                moveOffset = offset;
            }
        }

        void RenderPlaybackButtons(CSmArenaRulesMode@ mode, int positionMs, bool plus) {
            if (IconButton(Icons::Question + "##controls")) {
                App::openControls = true;
                UI::ShowOverlay();
                Meta::OpenSettings(Meta::ExecutingPlugin());
            } else if (UI::IsItemHovered()) {
                UI::SetTooltip("Open the Controls tab in settings");
            }
            bool disabled = positionMs < 0 || Playback::unlocking;
            UI::SameLine();
            UI::BeginDisabled(disabled);
            RenderSpeed(mode);
            UI::EndDisabled();
            UI::SameLine();
            UI::BeginDisabled(!Playback::HasSingleTarget() || Playback::unlocking);
            RenderCamera(mode, plus);
            UI::EndDisabled();
            bool paused = Playback::pausedMs >= 0;
            UI::SameLine();
            UI::BeginDisabled(disabled);
            RenderStep(mode, false, paused);
            UI::SameLine();
            string icon = paused ? Icons::Play : Icons::Pause;
            if (IconButton(icon + "###toggle-playback")) Playback::TogglePause(mode);
            if (UI::IsItemHovered()) UI::SetTooltip(paused ? "Play" : "Pause");
            UI::SameLine();
            RenderStep(mode, true, paused);
            RenderJumpMenu();
            UI::EndDisabled();
        }

        void RenderHome() {
            bool home = App::S_DefaultView;
            if (ToolButton(Icons::Home + "##reset-view", !home)) App::S_DefaultView = true;
            if (!UI::IsItemHovered(UI::HoveredFlags::AllowWhenDisabled)) return;
            if (home) {
                if (moveMode == MoveMode::Middle &&
                    UI::IsMouseClicked(UI::MouseButton::Middle)) pendingClick = ClickAction::ResetAll;
            } else {
                QueueClick(ClickAction::SaveHome, ClickAction::ResetAll);
            }
            string hint = home ?
                "Already at the saved position and width." :
                "Click to return home. Right-click to save this position and width.";
            UI::SetTooltip(hint + "\nMiddle-click to reset all Record Scrubber settings, including your saved home.");
        }

        float MenuOffset() {
            return UI::IsOverlayShown() ? menuHeight : 0;
        }

        void SaveHome() {
            App::S_HomeView = vec3(windowPos.x, Math::Max(0.0f, windowPos.y - MenuOffset()), windowSize.x);
            App::S_DefaultView = true;
        }

        vec3 HomeView(const TimelineLayout &in layout) {
            vec3 home = App::S_HomeView;
            if (home.z > 0) {
                home.y += MenuOffset();
                return home;
            }

            float scale = UI::GetScale();
            float width = Math::Min(defaultWidth * scale, Display::GetWidth() - 2 * screenMargin * scale);
            return vec3(
                (Display::GetWidth() - width) * 0.5f,
                Display::GetHeight() * 0.90f - layout.WindowHeight(),
                width
            );
        }

        void QueueClick(ClickAction right, ClickAction middle = ClickAction::None) {
            if (moveMode == MoveMode::Right && UI::IsItemClicked(UI::MouseButton::Right)) {
                pendingClick = right;
            } else if (moveMode == MoveMode::Middle && UI::IsItemClicked(UI::MouseButton::Middle)) {
                pendingClick = middle;
            }
        }

        void RunClick(CSmArenaRulesMode@ mode, ClickAction action) {
            switch (action) {
            case ClickAction::Pause : Playback::TogglePause(mode);
                break;
            case ClickAction::Restart : Playback::Scrub(mode, Playback::loopStartMs);
                break;
            case ClickAction::SaveHome : SaveHome();
                break;
            case ClickAction::Jump : OpenJumpMenu(Playback::pausedMs >= 0);
                break;
            case ClickAction::Speed : UI::OpenPopup("##speed-menu");
                break;
            case ClickAction::Camera : UI::OpenPopup("##camera-menu");
                break;
            case ClickAction::ResetSpeed : Playback::SetSpeed(mode, 1);
                break;
            case ClickAction::ResetCamera : ResetCamera(mode);
                break;
            case ClickAction::ResetPlayingJump : Meta::ExecutingPlugin().GetSetting("S_PlayingJumpMs").Reset();
                break;
            case ClickAction::ResetPausedJump : Meta::ExecutingPlugin().GetSetting("S_PausedJumpMs").Reset();
                break;
            case ClickAction::HideGhostsPlus : App::S_HideGhostsPlusScrubber = true;
                break;
            case ClickAction::ResetAll :
                Playback::SetSpeed(mode, 1);
                Playback::SetCamera(mode, false);
                startnew(App::ResetAllSettings);
                break;
            }
        }

        void UpdateMoveGesture(CSmArenaRulesMode@ mode, const TimelineLayout &in layout) {
            bool middle = UI::IsMouseDown(UI::MouseButton::Middle);
            bool right = UI::IsMouseDown(UI::MouseButton::Right);
            if (moveMode == MoveMode::MiddleRight) {
                if (!middle && !right) moveMode = MoveMode::None;
                return;
            }

            bool pressMiddle = UI::IsMouseClicked(UI::MouseButton::Middle);
            bool pressRight = UI::IsMouseClicked(UI::MouseButton::Right);
            if (moveMode == MoveMode::None &&
                (pressMiddle || pressRight) &&
                UI::IsMouseHoveringRect(windowPos, windowPos + windowSize, false)
            ) {
                moveMode = pressMiddle ? MoveMode::Middle : MoveMode::Right;
                moveOffset = UI::GetMousePos() - windowPos;
                releaseAt = 0;
                pendingClick = ClickAction::None;
            }
            if (moveMode != MoveMode::Middle && moveMode != MoveMode::Right) return;

            bool middleFirst = moveMode == MoveMode::Middle;
            if (middleFirst ? right : middle) {
                moveMode = MoveMode::MiddleRight;
                if (App::S_DefaultView) App::S_TimelineWidth = layout.TrackWidth(windowSize.x);
                pendingClick = ClickAction::None;
                @selection = null;
                scrubbing = false;
                return;
            }

            if (middleFirst ? middle : right) {
                auto button = middleFirst ? UI::MouseButton::Middle : UI::MouseButton::Right;
                if (UI::IsMouseDragging(button, 5 * pixelScale)) {
                    pendingClick = ClickAction::None;
                }
                releaseAt = 0;
                return;
            }
            if (releaseAt == 0) {
                releaseAt = Time::Now + chordGraceMs;
                releasePos = UI::GetMousePos();
            }
            if (Time::Now<releaseAt) return;
            if ((releasePos - windowPos - moveOffset).Length() <= 5 * pixelScale) {
                RunClick(mode, pendingClick);
            }
            pendingClick = ClickAction::None;
            moveMode = MoveMode::None;
        }

        void PositionWindow(const TimelineLayout &in layout) {
            bool mouseDown = UI::IsMouseDown(UI::MouseButton::Left);
            if (!mouseDown && moveMode == MoveMode::Left) moveMode = MoveMode::None;
            bool moving = (moveMode == MoveMode::MiddleRight &&
                           (UI::IsMouseDown(UI::MouseButton::Middle) || UI::IsMouseDown(UI::MouseButton::Right))) ||
                          (moveMode == MoveMode::Left && UI::IsMouseDragging(UI::MouseButton::Left));
            if (moving && UI::GetMousePos() - moveOffset != windowPos) App::S_DefaultView = false;
            float scale = pixelScale;
            vec3 home = HomeView(layout);
            home.z = Math::Max(home.z, layout.WindowWidth(minWidth));
            float pixel = Math::Max(1.0f, UI::GetScale());
            if (!mouseDown &&
                !moving &&
                Math::Abs(windowPos.x - home.x)<pixel &&
                Math::Abs(windowPos.y - home.y)<pixel &&
                Math::Abs(windowSize.x - home.z)<pixel
            ) {
                App::S_DefaultView = true;
            }
            if (!App::S_DefaultView && windowSize.x <= 0) return;
            vec2 pos = moving ? UI::GetMousePos() - moveOffset : windowPos;
            float width = layout.WindowWidth(App::S_TimelineWidth);
            if (App::S_DefaultView) {
                pos = vec2(home.x, home.y);
                width = home.z;
            }
            float visible = minVisible * scale;
            float x = Math::Clamp(pos.x, visible - width, Display::GetWidth() - visible);
            int height = layout.WindowHeight();
            float bottom = Math::Max(0.0f, float(Display::GetHeight()) - height);
            UI::SetNextWindowPos(
                int(x / UI::GetScale()),
                int(Math::Clamp(pos.y, 0.0f, bottom) / UI::GetScale()),
                UI::Cond::Always
            );
            UI::SetNextWindowSize(
                int(Math::Ceil(width / UI::GetScale())),
                int(Math::Ceil(height / UI::GetScale())),
                UI::Cond::Always
            );
        }

        void RenderGrip(const TimelineLayout &in layout, const vec2 &in pos) {
            UI::SetCursorScreenPos(vec2(pos.x, windowPos.y));
            vec2 hitSize(windowPos.x + windowSize.x - pos.x, windowSize.y);
            UI::InvisibleButton("##resize-timeline", hitSize / UI::GetScale());
            bool hovered = UI::IsItemHovered();
            bool active = UI::IsItemActive();
            if (hovered || active) UI::SetMouseCursor(UI::MouseCursor::ResizeEW);
            float x = UI::GetMousePos().x;
            uint64 now = Time::Now;
            if (UI::IsItemClicked()) {
                resizeX = x;
                resizeAt = now;
                if (UI::IsMouseDoubleClicked(UI::MouseButton::Left)) {
                    App::S_TimelineWidth = layout.TrackWidth(HomeView(layout).z);
                    resizeWidth = App::S_TimelineWidth;
                } else {
                    resizeWidth = layout.TrackWidth(windowSize.x);
                }
            }
            if (active && UI::IsMouseDragging(UI::MouseButton::Left, 1.0f)) {
                App::S_DefaultView = false;
                float scale = pixelScale;
                float delta = (x - resizeX) / scale;
                float step = float(Math::Min(now - resizeAt, uint64(100))) * 0.8f;
                float right = Display::GetWidth() - screenMargin * scale;
                if (x >= right && delta >= 0) {
                    delta += step;
                } else if (x <= screenMargin * scale && delta <= 0) {
                    delta -= step;
                }
                resizeAt = now;
                resizeX = x;
                resizeWidth = Math::Max(float(layout.minTrackWidth), resizeWidth + delta);
                App::S_TimelineWidth = int(resizeWidth);
                float nextWidth = layout.WindowWidth(App::S_TimelineWidth);
                windowPos.x = Math::Clamp(windowPos.x, minVisible * scale - nextWidth, right - nextWidth);
            } else if (hovered) {
                UI::SetTooltip("Drag to resize. Hold at the screen edge to keep resizing.\nDouble-click to restore the home width.");
            }

            auto draw = UI::GetWindowDrawList();
            vec4 color = hovered || active ? vec4(0.58f, 0.95f, 1, 1) : vec4(0.75f, 0.82f, 0.92f, 0.65f);
            float width = gripWidth * pixelScale;
            for (int i = 1; i <= 3; i++) {
                float lineX = pos.x + width * i / 4;
                draw.AddLine(
                    vec2(lineX, pos.y + layout.rowsHeight * 0.1f),
                    vec2(lineX, pos.y + layout.rowsHeight * 0.9f),
                    color,
                    width / 10
                );
            }
        }

        class Track {
            float left;
            float right;
            float y;
            float radius;
            int firstMs = 0;
            int spanMs;
            int limitMs;
            bool canUnlock = false;
            int get_endMs() const {
                return firstMs + spanMs;
            }
            bool showEdges = false;
            float panSpeed = 0;

            Track(const vec4 &in rect, int scrubLimitMs) {
                float height = trackHeight * pixelScale;
                radius = height * 0.22f;
                left = rect.x + radius;
                right = rect.x + rect.z - radius;
                y = rect.y + height * 0.5f;
                spanMs = Playback::durationMs;
                limitMs = scrubLimitMs;
            }

            float Fraction(float x) {
                return Math::Clamp((x - left) / (right - left), 0.0f, 1.0f);
            }

            int TimeAt(float x) {
                return firstMs + int(double(Fraction(x)) * spanMs + 0.5);
            }

            float X(int timeMs) {
                return left + (right - left) * (float(timeMs - firstMs) / spanMs);
            }

            void Zoom(int positionMs, bool hovered, float mouseX, uint64 now, bool canPan) {
                showEdges = canPan;
                int durationMs = spanMs;
                bool looping = Playback::loopSpanMs> 0;
                spanMs = looping ? Playback::loopSpanMs : Playback::ZoomSpanMs();
                int maxStartMs = durationMs - spanMs;
                float fraction = Fraction(mouseX);
                if (zoomStartMs < 0 || (!hovered && !looping)) {
                    int start = hovered ? int(double(fraction) * maxStartMs + 0.5) : positionMs - spanMs / 2;
                    zoomStartMs = Math::Clamp(start, 0, maxStartMs);
                } else if (canPan &&
                    hovered &&
                    (fraction<edgeFraction || fraction> 1 - edgeFraction)
                ) {
                    panSpeed = fraction<edgeFraction ? fraction / edgeFraction - 1 : 1 - (1 - fraction) / edgeFraction;
                    uint64 elapsedMs = now - lastZoomAt;
                    if (elapsedMs <= 100) {
                        double deltaMs = double(panSpeed) * spanMs * double(elapsedMs) / 1000.0;
                        zoomStartMs = Math::Clamp(zoomStartMs + deltaMs, double(0), double(maxStartMs));
                    }
                }
                lastZoomAt = now;
                firstMs = int(zoomStartMs + 0.5);
            }
        }

        Selection@ selection;

        class Selection {
            int firstMs;
            int spanMs;
            int anchorMs;
            float anchorX;
            bool dragged = false;

            Selection(Track@ track, float mouseX) {
                firstMs = track.firstMs;
                spanMs = track.spanMs;
                anchorMs = track.TimeAt(mouseX);
                anchorX = mouseX;
            }
        }

        void RenderSelection(CSmArenaRulesMode@ mode, Track@ track, int positionMs, float mouseX) {
            if (!UI::IsMouseDown(UI::MouseButton::Middle)) mouseX = releasePos.x;
            track.firstMs = selection.firstMs;
            track.spanMs = selection.spanMs;
            DrawTrack(track, positionMs, mouseX, false);
            int cursorMs = track.TimeAt(mouseX);
            int fromMs = Math::Min(selection.anchorMs, cursorMs);
            int toMs = Math::Max(selection.anchorMs, cursorMs);
            if (Math::Abs(mouseX - selection.anchorX) >= 3 * pixelScale) selection.dragged = true;

            if (moveMode == MoveMode::Middle) {
                if (selection.dragged) DrawSelection(track, fromMs, toMs);
                return;
            }

            if (moveMode == MoveMode::None &&
                (selection.dragged ||
                 (releasePos - windowPos - moveOffset).Length() <= 5 * pixelScale)) FinishSelection(
                mode,
                fromMs,
                toMs
            );
            @selection = null;
        }

        void FinishSelection(CSmArenaRulesMode@ mode, int fromMs, int toMs) {
            if (selection.dragged) {
                if (!Playback::StartLoop(mode, fromMs, toMs)) return;
            } else if (!Playback::StartSection(mode, selection.anchorMs)) {
                UI::SetTooltip("That section starts beyond the available playtime.");
                return;
            }
            zoomStartMs = Playback::loopStartMs;
            lastZoomAt = Time::Now;
        }

        void DrawSelection(Track@ track, int fromMs, int toMs) {
            auto draw = UI::GetWindowDrawList();
            float x1 = track.X(fromMs);
            float x2 = track.X(toMs);
            float height = track.radius * 1.8f;
            float y = track.y;
            vec4 color = vec4(0.4f, 1, 0.82f, 1);
            draw.AddLine(
                vec2(x1, y),
                vec2(x2, y),
                vec4(0.15f, 0.9f, 0.65f, 0.35f),
                height * 2
            );
            draw.AddLine(
                vec2(x1, y - height),
                vec2(x1, y + height),
                color,
                2 * pixelScale
            );
            draw.AddLine(
                vec2(x2, y - height),
                vec2(x2, y + height),
                color,
                2 * pixelScale
            );
            string range = Time::Format(fromMs) + " - " + Time::Format(toMs);
            UI::SetTooltip(range + "  (" + Time::Format(toMs - fromMs) + ")");
        }

        void RenderTrack(CSmArenaRulesMode@ mode, int positionMs, float width) {
            auto buttons = UI::ButtonFlags::MouseButtonLeft | UI::ButtonFlags::MouseButtonMiddle;
            UI::InvisibleButton("##record-timeline", vec2(width, trackHitHeight) * guiScale, buttons);
            Track track(UI::GetItemRect(), Playback::ScrubLimit(mode));
            trackOnScreen = track.right> track.left &&
                            track.right> 0 &&
                            track.left < Display::GetWidth() &&
                            track.y >= 0 &&
                            track.y < Display::GetHeight();
            if (track.right <= track.left) return;
            if (track.limitMs < track.endMs) track.canUnlock = Playback::CanUnlock(mode);

            bool hovered = moveMode != MoveMode::MiddleRight && UI::IsItemHovered();
            bool clicked = moveMode != MoveMode::MiddleRight && UI::IsItemClicked();
            bool ctrl = UI::IsKeyDown(UI::Key::LeftCtrl) || UI::IsKeyDown(UI::Key::RightCtrl);
            if (!ctrl) ctrlZoomDismissed = false;
            if (clicked) {
                @selection = null;
                if ((Playback::loopSpanMs> 0 || zoomStartMs >= 0) && UI::IsMouseDoubleClicked(UI::MouseButton::Left)) {
                    Playback::StopLoop();
                    zoomStartMs = -1;
                    ctrlZoomDismissed = ctrl;
                    scrubbing = false;
                    DrawTrack(track, positionMs, UI::GetMousePos().x, false);
                    return;
                }
                scrubbing = true;
                scrubStartX = UI::GetMousePos().x;
                fineStartX = scrubStartX;
            }
            bool released = scrubbing && UI::IsMouseReleased(UI::MouseButton::Left);
            if (!UI::IsItemActive() || !UI::IsMouseDown(UI::MouseButton::Left)) scrubbing = false;
            float mouseX = UI::GetMousePos().x;
            bool dragging = (scrubbing || released) && Math::Abs(mouseX - scrubStartX) >= 1;
            if (selection !is null) {
                RenderSelection(mode, track, positionMs, mouseX);
                return;
            }

            bool canPan = (ctrl && !ctrlZoomDismissed) || Playback::loopSpanMs> 0;
            if (canPan || ((scrubbing || released) && zoomStartMs >= 0)) {
                track.Zoom(
                    positionMs,
                    hovered || scrubbing || released,
                    mouseX,
                    Time::Now,
                    canPan && moveMode == MoveMode::None
                );
                if (Playback::loopSpanMs > 0) {
                    Playback::MoveLoop(mode, track.firstMs);
                    track.firstMs = Playback::loopStartMs;
                }
            } else {
                zoomStartMs = -1;
            }

            if (moveMode == MoveMode::MiddleRight) {
                DrawTrack(track, positionMs, mouseX, false);
                return;
            }
            if (!scrubbing &&
                moveMode == MoveMode::Middle &&
                UI::IsItemClicked(UI::MouseButton::Middle)
            ) {
                @selection = Selection(track, mouseX);
                DrawTrack(track, positionMs, mouseX, false);
                return;
            }

            QueueClick(ClickAction::Pause);
            int marker = DrawTrack(track, positionMs, mouseX, hovered && !dragging);
            if (!hovered &&
                !dragging &&
                !clicked &&
                !released
            ) return;

            bool fine = dragging && (UI::IsKeyDown(UI::Key::LeftShift) || UI::IsKeyDown(UI::Key::RightShift));
            if (!fine) fineStartX = mouseX;
            float seekX = fine ? fineStartX + (mouseX - fineStartX) * 0.1f : mouseX;
            int targetMs = marker >= 0 ? Playback::checkpoints[marker] : track.TimeAt(seekX);
            int limitMs = track.limitMs;
            if (clicked || dragging) {
                bool unlockDrag = dragging && scrubbing && UI::IsMouseDragging(UI::MouseButton::Left);
                if (Playback::unlocking) {
                    if (dragging &&
                        Playback::unlockVersion == Playback::rangeVersion) Playback::unlockTargetMs = targetMs;
                } else if (unlockDrag &&
                    targetMs > limitMs &&
                    track.canUnlock
                ) {
                    RequestUnlock(targetMs);
                } else {
                    Playback::Scrub(mode, Math::Min(targetMs, limitMs));
                }
            } else if (!scrubbing) {
                float wheel = UI::GetMouseWheelDelta();
                if (wheel != 0 && positionMs >= 0) {
                    int steps = Math::Max(1, int(Math::Abs(wheel)));
                    int stepMs = (wheel > 0 ? steps :-steps) * Math::Clamp(App::S_WheelStepMs, 1, 5000);
                    int nextMs = int(Math::Clamp(int64(positionMs) + stepMs, int64(0), int64(limitMs)));
                    Playback::Scrub(mode, nextMs);
                }
            }

            string hint = Time::Format(targetMs);
            if (marker >= 0) hint = "CP " + (marker + 1) + "  " + hint;
            if (zoomStartMs >= 0) {
                hint += "   [" + Time::Format(track.firstMs) + " - " + Time::Format(track.endMs) + "]";
            }
            if (targetMs > limitMs) {
                hint += "\nAvailable up to " + Time::Format(limitMs);
                hint += "\n" + Playback::UnlockStatus(track.canUnlock);
            }
            if (positionMs < 0) hint += "\nClick to sync playback here.";
            if (zoomStartMs >= 0) hint += "\nDouble-click to zoom out";
            UI::SetTooltip(hint);
        }

        void DrawEdge(UI::DrawList@ draw, Track@ track, int direction, bool available) {
            float radius = track.radius;
            float outer = direction < 0 ? track.left - radius : track.right + radius;
            float inner = outer - direction * (radius + (track.right - track.left) * edgeFraction);
            float speed = available ? Math::Max(0.0f, direction * track.panSpeed) : 0.0f;
            float alpha = available ? 0.23f + 0.42f * speed : 0.08f;
            float y = track.y;
            vec4 tint = vec4(0.20f, 0.85f, 1, alpha);
            vec4 ink = vec4(0.58f, 0.95f, 1, available ? 0.8f + 0.2f * speed : 0.3f);
            draw.AddLine(
                vec2(outer, y),
                vec2(inner, y),
                tint,
                radius * 4
            );
            draw.AddLine(
                vec2(inner, y - radius * 2),
                vec2(inner, y + radius * 2),
                ink,
                radius * 0.25f
            );
            float center = (inner + outer) * 0.5f;
            float offset = direction * radius * 0.55f;
            vec2 tip(center + offset, y);
            draw.AddLine(
                vec2(center - offset, y - radius),
                tip,
                ink,
                radius * 0.4f
            );
            draw.AddLine(
                tip,
                vec2(center - offset, y + radius),
                ink,
                radius * 0.4f
            );
        }

        const array<int> rulerSteps = {
            1,
            2,
            5,
            10,
            20,
            50,
            100,
            200,
            500,
            1000,
            2000,
            5000,
            10000,
            15000,
            30000,
            60000,
            120000,
            300000,
            600000,
            900000,
            1800000,
            3600000,
            7200000,
            18000000,
            36000000,
            72000000,
            180000000,
            360000000,
            720000000
        };

        void DrawRuler(UI::DrawList@ draw, Track@ track) {
            UI::PushFontSize(rulerFontSize * guiScale);
            float scale = pixelScale;
            float spacing = UI::MeasureString(Time::Format(track.endMs)).x + 20 * scale;
            double msPerPixel = double(track.spanMs) / (track.right - track.left);
            uint index = 0;
            while (index + 1 < rulerSteps.Length && rulerSteps[index] < spacing * msPerPixel) {
                index++;
            }
            int major = rulerSteps[index];
            int minor = major % 5 == 0 ? major / 5 : Math::Max(1, major / 2);
            float y = track.y + track.radius * 2;
            vec4 ink(0.78f, 0.85f, 0.93f, 0.85f);
            vec4 faint(0.70f, 0.79f, 0.89f, 0.45f);
            int first = track.TimeAt(0);
            int last = track.TimeAt(Display::GetWidth());
            for (int64 tick = first - first % minor; tick <= last; tick += minor) {
                float x = track.X(int(tick));
                if (x < track.left ||
                    x < 0 ||
                    x > Display::GetWidth()
                ) continue;
                bool labeled = tick % major == 0;
                float height = (labeled ? 3 : 1.5f) * scale;
                draw.AddLine(
                    vec2(x, y),
                    vec2(x, y + height),
                    labeled ? ink : faint,
                    scale
                );
                if (!labeled) continue;
                string label = Time::Format(int(tick));
                if (major >= 1000) label = label.Split(".")[0];
                float labelWidth = UI::MeasureString(label).x;
                if (track.right - labelWidth < track.left) continue;
                float left = Math::Clamp(x - labelWidth * 0.5f, track.left, track.right - labelWidth);
                draw.AddText(vec2(left, y + 3 * scale), ink, label);
            }
            UI::PopFontSize();
        }

        int DrawTrack(Track@ track, int positionMs, float mouseX, bool active) {
            auto draw = UI::GetWindowDrawList();
            float y = track.y;
            float radius = track.radius;
            DrawRuler(draw, track);
            float thickness = radius * 0.7f;
            vec4 accent = vec4(1);
            vec4 base = vec4(1, 1, 1, active ? 0.85f : 0.65f);
            draw.AddLine(
                vec2(track.left, y),
                vec2(track.right, y),
                base,
                thickness
            );
            if (positionMs > track.firstMs) {
                float x = track.X(Math::Min(positionMs, track.endMs));
                draw.AddLine(
                    vec2(track.left, y),
                    vec2(x, y),
                    accent,
                    thickness
                );
            }
            bool yellow = Playback::unlocking || (track.canUnlock && Playback::interruptedUnlocks == 0);
            vec4 unavailable = yellow ? vec4(1, 0.9f, 0.15f, 1) : vec4(1, 0.38f, 0.40f, 1);
            if (track.limitMs < track.endMs) {
                float x = track.X(Math::Max(track.firstMs, track.limitMs));
                draw.AddLine(
                    vec2(x, y),
                    vec2(track.right, y),
                    unavailable,
                    thickness
                );
            }
            if (track.showEdges) {
                DrawEdge(draw, track, -1, track.firstMs > 0);
                DrawEdge(draw, track, 1, track.endMs < Playback::durationMs);
            }

            float nearest = trackHitHeight * 0.22f * pixelScale;
            int marker = -1;
            for (uint i = 0; i < Playback::checkpoints.Length; i++) {
                int splitMs = Playback::checkpoints[i];
                if (splitMs < track.firstMs) continue;
                if (splitMs > track.endMs) break;
                float x = track.X(splitMs);
                float distance = Math::Abs(mouseX - x);
                if (active && distance < nearest) {
                    marker = int(i);
                    nearest = distance;
                }

                float height = radius * 1.35f;
                vec4 color = splitMs > track.limitMs ? unavailable : vec4(1, 0.78f, 0.34f, 1);
                draw.AddLine(
                    vec2(x, y - height),
                    vec2(x, y + height),
                    color,
                    radius * 0.4f
                );
            }
            if (positionMs >= track.firstMs && positionMs <= track.endMs) {
                draw.AddCircleFilled(vec2(track.X(positionMs), y), radius, accent);
            }
            return marker;
        }
    }
}
