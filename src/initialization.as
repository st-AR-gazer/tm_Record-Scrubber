void Main() {
    RecordScrubber::App::Start();
}

void OnEnabled() {
    RecordScrubber::App::Start();
}

void Update(float dt) {
    RecordScrubber::App::Update();
}

void RenderMenuMain() {
    RecordScrubber::Ui::menuHeight = UI::GetWindowSize().y;
}

void RenderMenu() {
    RecordScrubber::App::RenderMenu();
}

#if DEPENDENCY_GHOSTS_PP
void RenderEarly() {
    RecordScrubber::App::HideGhostsPlusScrubber();
}
#endif

void Render() {
#if DEPENDENCY_GHOSTS_PP
    RecordScrubber::GhostsPlus::RestoreScrubber();
#endif
    RecordScrubber::App::Render();
}

void OnDisabled() {
    RecordScrubber::App::Shutdown();
}

void OnDestroyed() {
    RecordScrubber::App::Shutdown();
}
