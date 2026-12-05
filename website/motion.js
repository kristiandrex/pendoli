(() => {
  const canvas = document.querySelector("#mobile");
  const context = canvas.getContext("2d");
  if (!context) return;

  const width = canvas.width;
  const height = canvas.height;
  const scale = 2.72;
  const offsetX = 115;
  const offsetY = -36;
  const preference = window.matchMedia("(prefers-reduced-motion: reduce)");

  // Exact paths from Assets/app-icon.svg (viewBox 0 0 192 192).
  const arm = new Path2D("M36 62 C74 44 120 32 161 36");
  const pieces = [
    {
      pivot: [39, 60],
      frequency: 2.64,
      cord: new Path2D("M0 0 V54"),
      silhouette: new Path2D("M0 50 C11 49 26 60 33 72 C40 84 26 91 9 97 C-6 103 -17 98 -19 86 C-22 74 -16 54 -6 51 Q-3 50 0 50 Z"),
      light: [-6, 65, 2, 6, 75, 42],
      tones: ["#fffefa", "#dce8ff", "#8197c6"],
    },
    {
      pivot: [99, 40],
      frequency: 2.64,
      cord: new Path2D("M0 0 V45"),
      silhouette: new Path2D("M0 41 C8 41 16 52 17 61 C18 70 11 77 1 77 C-9 77 -15 72 -15 64 C-16 54 -9 42 0 41 Z"),
      light: [-5, 53, 2, 3, 61, 26],
      tones: ["#ffffff", "#edf1fd", "#a4b3d5"],
    },
    {
      pivot: [157, 36],
      frequency: 2.64,
      cord: new Path2D("M0 0 V32"),
      silhouette: new Path2D("M0 29 C6 29 13 36 13 43 C14 51 7 55 0 55 C-7 55 -13 50 -12 43 C-11 36 -6 29 0 29 Z"),
      light: [-4, 37, 1.5, 2, 44, 20],
      tones: ["#fffefa", "#dce6fb", "#8a9cbc"],
    },
  ];

  const angles = preference.matches ? [-.175, -.175, -.175] : [-.16, .14, -.09];
  const velocities = [.16, -.22, .12];
  const limit = .48;
  let elapsed = 0;
  let frame = 0;
  let previousTime = 0;
  let visible = false;
  let paused = preference.matches;
  let grabbed = null;
  let demoPull = 0;
  let pointerTarget = 0;
  let pointerBias = 0;
  let lastScrollY = window.scrollY;
  const finePointer = window.matchMedia("(pointer: fine)");

  const clamp = (value, bound) => Math.max(-bound, Math.min(bound, value));

  function draw() {
    const sx = canvas.width / width;
    const sy = canvas.height / height;
    context.setTransform(sx, 0, 0, sy, 0, 0);
    context.clearRect(0, 0, width, height);

    context.save();
    context.translate(offsetX, offsetY);
    context.scale(scale, scale);
    context.translate(99, 40);
    context.rotate(pointerBias * .12);
    context.translate(-99, -40);
    context.lineCap = "round";
    context.lineJoin = "round";
    context.strokeStyle = "#131927";

    context.lineWidth = 3.4;
    context.stroke(arm);

    context.lineWidth = 2.1;
    pieces.forEach((piece, index) => {
      context.save();
      context.translate(...piece.pivot);
      context.rotate(angles[index]);
      context.stroke(piece.cord);

      context.fillStyle = "#1A699C";
      context.fill(piece.silhouette);
      context.restore();
    });
    context.restore();
  }

  function resize() {
    const box = canvas.getBoundingClientRect();
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    canvas.width = Math.max(1, Math.round(box.width * dpr));
    canvas.height = Math.max(1, Math.round(box.height * dpr));
    draw();
  }

  function step(dt) {
    elapsed += dt;
    pointerBias += (pointerTarget - pointerBias) * Math.min(1, dt * 3.2);

    const meanAngle = (angles[0] + angles[1] + angles[2]) / pieces.length;
    const meanVelocity = (velocities[0] + velocities[1] + velocities[2]) / pieces.length;
    // Gentle autonomous sway stays active on mobile and when the pointer is at rest.
    const drive = .28 * Math.sin(2.64 * elapsed);

    for (const [index, piece] of pieces.entries()) {
      if (grabbed?.index === index) continue;

      const target = pointerBias * (1 - index * .06);
      const gravity = -(piece.frequency ** 2) * Math.sin(angles[index] - target);
      const coupling = 5.6 * (meanAngle - angles[index]) + 1.1 * (meanVelocity - velocities[index]);
      const pull = index === 0 ? demoPull * .9 : 0;
      velocities[index] += (gravity + coupling - .88 * velocities[index] + drive + pull) * dt;

      const next = angles[index] + velocities[index] * dt;
      angles[index] = clamp(next, limit);
      if (angles[index] !== next) velocities[index] = 0;
    }
  }

  function move(now) {
    const dt = Math.min((now - (previousTime || now)) / 1000, .04) / 4;
    previousTime = now;
    for (let index = 0; index < 4; index += 1) step(dt);
    draw();
    frame = requestAnimationFrame(move);
  }

  function refreshLoop() {
    cancelAnimationFrame(frame);
    previousTime = 0;
    if (visible && !paused) frame = requestAnimationFrame(move);
  }

  function setPaused(next) {
    paused = next;
    if (paused && grabbed) {
      const { id, index } = grabbed;
      grabbed = null;
      velocities[index] = 0;
      canvas.releasePointerCapture(id);
    }

    canvas.tabIndex = paused ? -1 : 0;
    canvas.toggleAttribute("data-motion", !paused);
    refreshLoop();
  }

  function point(event) {
    const box = canvas.getBoundingClientRect();
    const cx = (event.clientX - box.left) * width / box.width;
    const cy = (event.clientY - box.top) * height / box.height;
    return [(cx - offsetX) / scale, (cy - offsetY) / scale];
  }

  function pointerAngle([x, y], [pivotX, pivotY]) {
    return Math.atan2(pivotX - x, y - pivotY);
  }

  canvas.addEventListener("pointerdown", (event) => {
    if (paused || grabbed || !event.isPrimary || event.button !== 0) return;

    const position = point(event);
    context.save();
    context.setTransform(1, 0, 0, 1, 0, 0);
    const index = pieces.findIndex((piece, idx) => {
      const x = position[0] - piece.pivot[0];
      const y = position[1] - piece.pivot[1];
      const sin = Math.sin(angles[idx]);
      const cos = Math.cos(angles[idx]);
      return context.isPointInPath(piece.silhouette, x * cos + y * sin, y * cos - x * sin);
    });
    context.restore();
    if (index < 0) return;

    canvas.setPointerCapture(event.pointerId);
    grabbed = {
      index,
      id: event.pointerId,
      offset: angles[index] - pointerAngle(position, pieces[index].pivot),
      initialAngle: angles[index],
      moved: false,
      time: event.timeStamp,
    };
    velocities[index] = 0;
  });

  canvas.addEventListener("pointermove", (event) => {
    if (grabbed?.id !== event.pointerId) return;

    const { index, offset, time } = grabbed;
    const angle = clamp(pointerAngle(point(event), pieces[index].pivot) + offset, limit);
    const dt = Math.max((event.timeStamp - time) / 1000, .01);
    velocities[index] = clamp((angle - angles[index]) / dt, 2);
    angles[index] = angle;
    grabbed.moved ||= Math.abs(angle - grabbed.initialAngle) > .025;
    grabbed.time = event.timeStamp;
  });

  function release(event) {
    if (grabbed?.id !== event.pointerId) return;
    const { index, moved, time } = grabbed;
    grabbed = null;
    if (event.type !== "pointerup" || event.timeStamp - time > 85) velocities[index] = 0;
    if (event.type === "pointerup" && !moved) velocities[index] += angles[index] < 0 ? .55 : -.55;
  }

  canvas.addEventListener("pointerup", release);
  canvas.addEventListener("pointercancel", release);
  canvas.addEventListener("lostpointercapture", release);

  canvas.addEventListener("keydown", (event) => {
    if (paused || !["ArrowLeft", "ArrowRight"].includes(event.key)) return;

    event.preventDefault();
    if (!event.repeat) velocities[0] += event.key === "ArrowRight" ? -.75 : .75;
  });

  window.addEventListener("pointermove", (event) => {
    if (paused || grabbed || !visible || !finePointer.matches || event.pointerType !== "mouse") return;

    const box = canvas.getBoundingClientRect();
    const centerX = box.left + box.width / 2;
    const normX = clamp((event.clientX - centerX) / Math.max(window.innerWidth * .45, 240), -1, 1);
    pointerTarget = -normX * .16;
  }, { passive: true });

  document.documentElement.addEventListener("pointerleave", () => {
    pointerTarget = 0;
  });

  window.addEventListener("scroll", () => {
    const delta = window.scrollY - lastScrollY;
    lastScrollY = window.scrollY;
    if (paused || grabbed || !visible || finePointer.matches) return;

    const impulse = clamp(-delta * .003, -.12, .12);
    for (let index = 0; index < velocities.length; index += 1) {
      velocities[index] = clamp(velocities[index] + impulse, -1.6, 1.6);
    }
  }, { passive: true });

  document.querySelector("#demo").addEventListener("pendoli-motion", ({ detail }) => {
    if (paused) return;

    demoPull = detail.pull ?? 0;
    if (detail.direction) velocities[0] += detail.direction * .48;
  });

  preference.addEventListener("change", () => setPaused(preference.matches));
  canvas.hidden = false;
  canvas.previousElementSibling.hidden = true;
  setPaused(paused);
  resize();
  new ResizeObserver(resize).observe(canvas);
  new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    refreshLoop();
  }).observe(canvas);
})();
