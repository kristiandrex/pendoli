const demo = document.querySelector("#demo");
const displays = [...demo.querySelectorAll(".display")];
const demoStatus = demo.querySelector('[role="status"]');
const demoHint = demo.querySelector(".demo-hint");
const modeButtons = [...demo.querySelectorAll("[data-mode]")];
const controls = [...demo.querySelectorAll("[data-target]")];
const barFullscreenButton = demo.querySelector('[data-action="fullscreen"]');
const desktopCount = displays[0].querySelectorAll(".desktop").length;
const strips = displays.map((display) => display.querySelector(".desktop-strip"));
const stateLabels = displays.map((display) => display.querySelector(".display-state"));
const huds = displays.map((display) => display.querySelector("[data-hud]"));
const film = demo.querySelector("#demo-film");
const player = demo.querySelector(".demo-player");
const playButton = demo.querySelector(".play-toggle");
const progress = demo.querySelector(".film-progress");
const fullscreenButton = demo.querySelector(".fullscreen-toggle");
const renameControl = demo.querySelector("[data-rename-control]");
const emojiButton = demo.querySelector("[data-emoji-cycle]");
const nameInput = demo.querySelector("#group-name-input");

const groups = [
  { emoji: "📚", name: "Study" },
  { emoji: "💼", name: "Work" },
  { emoji: "📝", name: "Writing" },
];
const emojiCycle = ["📚", "💼", "📝", "💻", "🎮", "🎨", ""];

const HINTS = {
  pendoli: 'Displays switch together, full screen keeps the other active, and group names follow into Mission Control and the HUD. Drag a screen or press <kbd>←</kbd> <kbd>→</kbd>.',
  default: 'With macOS default (separate Spaces), each display switches on its own. Drag either screen or press <kbd>←</kbd> <kbd>→</kbd>.',
  shared: 'With macOS shared Spaces, displays switch together, but full screen turns the other display black. Try Full screen.'
};

let drag = null;
let activeDisplay = displays[0];
let hudTimer = 0;

function currentMode() {
  return demo.dataset.mode;
}

function desktopOf(display) {
  return Number(display.dataset.desktop);
}

function isFullscreen() {
  return demo.dataset.fullscreen === "true";
}

function isRightBlack() {
  return currentMode() === "shared" && desktopOf(displays[0]) === 1 && isFullscreen();
}

function groupLabel(desktopNumber) {
  if (currentMode() !== "pendoli") return `Desktop ${desktopNumber}`;

  const group = groups[desktopNumber - 1];
  const trimmedName = group.name.trim();
  const resolvedName = trimmedName || `Desktop ${desktopNumber}`;
  return group.emoji ? `${group.emoji} ${resolvedName}` : resolvedName;
}

function showHud(display, desktopNumber) {
  clearTimeout(hudTimer);
  for (const hud of huds) hud.classList.remove("is-visible");
  if (currentMode() !== "pendoli") return;

  const targetHud = huds[displays.indexOf(display)] || huds[0];
  targetHud.textContent = groupLabel(desktopNumber);
  void targetHud.offsetWidth;
  targetHud.classList.add("is-visible");

  hudTimer = setTimeout(() => {
    targetHud.classList.remove("is-visible");
  }, 1250);
}

function updateLabels() {
  const leftDesktop = desktopOf(displays[0]);
  const rightDesktop = desktopOf(displays[1]);

  stateLabels[0].textContent = leftDesktop === 1 && isFullscreen() ? "Full screen" : groupLabel(leftDesktop);
  stateLabels[1].textContent = isRightBlack() ? "Black screen" : groupLabel(rightDesktop);

  const activeDesktop = desktopOf(activeDisplay);
  for (const control of controls) {
    const target = Number(control.dataset.target);
    control.textContent = groupLabel(target);
    control.setAttribute("aria-pressed", String(target === activeDesktop));
  }

  barFullscreenButton.setAttribute("aria-pressed", String(isFullscreen()));

  const isPendoli = currentMode() === "pendoli";
  renameControl.hidden = !isPendoli;

  if (isPendoli) {
    const currentGroup = groups[activeDesktop - 1];
    emojiButton.textContent = currentGroup.emoji || "☺";
    emojiButton.dataset.empty = String(!currentGroup.emoji);
    nameInput.placeholder = `Desktop ${activeDesktop}`;
    if (document.activeElement !== nameInput) {
      nameInput.value = currentGroup.name;
    }
  }
}

function announce() {
  const leftDesktop = desktopOf(displays[0]);
  const rightDesktop = desktopOf(displays[1]);
  const leftView = leftDesktop === 1 && isFullscreen()
    ? "Video full screen"
    : displays[0].querySelectorAll(".desktop")[leftDesktop - 1].dataset.view;
  const rightView = isRightBlack()
    ? "Black screen"
    : displays[1].querySelectorAll(".desktop")[rightDesktop - 1].dataset.view;

  demoStatus.textContent = `Left display: ${groupLabel(leftDesktop)}, ${leftView}. Right display: ${groupLabel(rightDesktop)}, ${rightView}.`;
}

function syncVideoPlayback() {
  if (desktopOf(displays[0]) !== 1) film.pause();
  else if (isFullscreen() && film.paused) playFilm();
}

function playFilm() {
  film.play().catch(() => {
    demoStatus.textContent = "The video could not play. Its poster is shown.";
  });
}

function setMode(mode) {
  demo.dataset.mode = mode;
  for (const button of modeButtons) {
    button.setAttribute("aria-checked", String(button.dataset.mode === mode));
  }

  demoHint.innerHTML = HINTS[mode];
  if (mode !== "pendoli") {
    demo.dispatchEvent(new CustomEvent("pendoli-motion", { detail: { pull: 0 } }));
    for (const hud of huds) hud.classList.remove("is-visible");
  }

  if (mode !== "default") {
    const targetDesktop = desktopOf(activeDisplay);
    for (const display of displays) {
      display.classList.toggle("is-leading", display === activeDisplay);
      display.dataset.desktop = targetDesktop;
    }
    syncVideoPlayback();
  }

  updateLabels();
  announce();
}

function setFullscreen(active) {
  demo.dataset.fullscreen = String(active);
  const label = active ? "Exit full screen" : "Enter full screen";
  fullscreenButton.setAttribute("aria-label", label);
  fullscreenButton.title = label;

  if (active && desktopOf(displays[0]) !== 1) {
    switchDesktop(1, displays[0]);
  }

  updateLabels();
  announce();
  if (active && desktopOf(displays[0]) === 1 && film.paused) playFilm();
}

playButton.addEventListener("click", () => {
  if (film.paused) playFilm();
  else film.pause();
});

function updatePlayback() {
  player.toggleAttribute("data-playing", !film.paused);
  const label = film.paused ? "Play video" : "Pause video";
  playButton.setAttribute("aria-label", label);
  playButton.title = label;
}

film.addEventListener("play", updatePlayback);
film.addEventListener("pause", updatePlayback);
film.addEventListener("timeupdate", () => {
  progress.value = film.duration ? film.currentTime / film.duration : 0;
});

for (const button of modeButtons) {
  button.addEventListener("click", () => {
    setMode(button.dataset.mode);
  });
}

fullscreenButton.addEventListener("click", () => {
  if (!drag) setFullscreen(!isFullscreen());
});

barFullscreenButton.addEventListener("click", () => {
  if (!drag) setFullscreen(!isFullscreen());
});

nameInput.addEventListener("input", () => {
  const desktopNumber = desktopOf(activeDisplay);
  groups[desktopNumber - 1].name = nameInput.value;
  updateLabels();
  showHud(activeDisplay, desktopNumber);
});

emojiButton.addEventListener("click", () => {
  const desktopNumber = desktopOf(activeDisplay);
  const group = groups[desktopNumber - 1];
  const currentIndex = emojiCycle.indexOf(group.emoji);
  group.emoji = emojiCycle[(currentIndex + 1) % emojiCycle.length];
  updateLabels();
  showHud(activeDisplay, desktopNumber);
  announce();
});

function switchDesktop(desktop, source = activeDisplay) {
  const direction = Math.sign(desktop - desktopOf(source));
  if (drag || desktop < 1 || desktop > desktopCount || !direction) return false;

  activeDisplay = source;
  const targets = currentMode() === "default" ? [source] : displays;

  for (const display of targets) {
    display.dataset.desktop = desktop;
  }

  for (const display of displays) {
    display.classList.toggle("is-leading", display === source);
  }

  syncVideoPlayback();
  updateLabels();
  announce();

  if (currentMode() === "pendoli") {
    showHud(source, desktop);
    demo.dispatchEvent(new CustomEvent("pendoli-motion", { detail: { direction } }));
  }

  return true;
}

demo.addEventListener("click", (event) => {
  const button = event.target.closest("button[data-target]");
  if (button) switchDesktop(Number(button.dataset.target), activeDisplay);
});

demo.addEventListener("keydown", (event) => {
  if (event.target.closest(".group-rename")) return;

  if (isFullscreen() && desktopOf(displays[0]) === 1 && event.key === "Escape") {
    setFullscreen(false);
    fullscreenButton.focus();
    return;
  }

  const display = event.target.closest(".display") || (event.target.closest(".desktop-controls") && activeDisplay);
  if (!display || event.target.closest(".player-controls") || event.altKey || event.metaKey || event.shiftKey) return;
  if (event.key !== "ArrowLeft" && event.key !== "ArrowRight") return;

  event.preventDefault();
  if (!event.repeat) {
    const step = event.key === "ArrowRight" ? 1 : -1;
    switchDesktop(desktopOf(display) + step, display);
  }
});

for (const display of displays) {
  const screen = display.querySelector(".screen");
  const strip = screen.querySelector(".desktop-strip");

  screen.tabIndex = 0;
  screen.setAttribute("aria-describedby", "demo-instructions");

  screen.addEventListener("pointerdown", (event) => {
    if (event.target.closest(".player-controls") || drag || !event.isPrimary || event.button !== 0) return;

    activeDisplay = display;
    updateLabels();
    screen.focus({ preventScroll: true });
    screen.setPointerCapture(event.pointerId);
    drag = { screen, id: event.pointerId, x: event.clientX, y: event.clientY };
  });

  screen.addEventListener("pointermove", (event) => {
    if (drag?.screen !== screen || drag.id !== event.pointerId) return;

    const distance = event.clientX - drag.x;
    const vertical = event.clientY - drag.y;
    if (!strip.classList.contains("is-dragging") && Math.abs(distance) < Math.max(6, Math.abs(vertical))) return;

    const step = distance < 0 ? 1 : -1;
    const target = desktopOf(display) + step;
    const available = target >= 1 && target <= desktopCount;
    const offset = available ? Math.min(Math.abs(distance), screen.clientWidth) : 0;
    const pull = step * offset / screen.clientWidth;

    for (const movingStrip of currentMode() === "shared" ? strips : [strip]) {
      movingStrip.classList.add("is-dragging");
      movingStrip.style.setProperty("--drag-x", `${pull * -100}%`);
    }

    if (currentMode() === "pendoli") demo.dispatchEvent(new CustomEvent("pendoli-motion", { detail: { pull } }));
  });

  function finishDrag(event) {
    if (drag?.screen !== screen || drag.id !== event.pointerId) return;

    const distance = event.clientX - drag.x;
    const vertical = event.clientY - drag.y;
    const threshold = Math.min(72, screen.clientWidth * 0.2);

    const previewed = strip.classList.contains("is-dragging");
    drag = null;

    for (const movingStrip of strips) {
      movingStrip.classList.remove("is-dragging");
      movingStrip.style.removeProperty("--drag-x");
    }

    if (event.type === "pointerup" && Math.abs(distance) >= Math.max(threshold, Math.abs(vertical))) {
      if (switchDesktop(desktopOf(display) + (distance < 0 ? 1 : -1), display)) return;
    }

    if (previewed && currentMode() === "pendoli") {
      demo.dispatchEvent(new CustomEvent("pendoli-motion", { detail: { direction: 0 } }));
    }
  }

  screen.addEventListener("pointerup", finishDrag);
  screen.addEventListener("pointercancel", finishDrag);
  screen.addEventListener("lostpointercapture", finishDrag);

  let lastWheel = -Infinity;
  let wheelDistance = 0;
  let wheelSwitched = false;

  screen.addEventListener("wheel", (event) => {
    const units = event.deltaMode;
    if (drag || event.ctrlKey || event.metaKey || Math.abs(event.deltaX) <= Math.abs(event.deltaY)) return;

    if (event.cancelable) event.preventDefault();
    if (event.timeStamp - lastWheel > 180) {
      wheelDistance = 0;
      wheelSwitched = false;
    }
    lastWheel = event.timeStamp;
    if (wheelSwitched) return;

    const pixelsPerUnit = units === 1 ? 16 : units === 2 ? screen.clientWidth : 1;
    wheelDistance += event.deltaX * pixelsPerUnit;
    if (Math.abs(wheelDistance) < 45) return;

    // Momentum can send multiple wheel events after a single swipe.
    wheelSwitched = true;
    switchDesktop(desktopOf(display) + Math.sign(wheelDistance), display);
  }, { passive: false });
}

updateLabels();
demoHint.innerHTML = HINTS[currentMode()];
demo.querySelectorAll("[data-demo-only]").forEach((element) => { element.hidden = false; });
