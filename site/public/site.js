const tour = document.querySelector("#tour");
const screen = tour.querySelector(".screen");
const caption = tour.querySelector("figcaption span");
const fullSize = tour.querySelector("figcaption a");
const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
const easeOut = "cubic-bezier(.23, 1, .32, 1)";
let requestedView;

for (const view of tour.querySelectorAll(".views a")) {
  view.addEventListener("click", async (event) => {
    if (event.metaKey || event.ctrlKey || event.altKey || event.shiftKey) return;
    event.preventDefault();
    requestedView = view;
    if (view.hasAttribute("aria-current")) {
      caption.textContent = view.dataset.caption;
      return;
    }
    const image = new Image(1380, 900);
    image.alt = view.dataset.alt;
    image.src = view.href;
    try {
      await image.decode();
    } catch {
      if (requestedView === view) caption.textContent = "Could not load this preview. Try again.";
      return;
    }
    if (requestedView !== view) return;
    tour.querySelector("[aria-current]").removeAttribute("aria-current");
    view.setAttribute("aria-current", "true");
    const previous = screen.querySelector("img");
    screen.replaceChildren(image);
    if (event.detail && !reducedMotion.matches && previous.animate) {
      previous.className = "outgoing";
      previous.alt = "";
      screen.append(previous);
      const fade = previous.animate({ opacity: [1, 0] }, { duration: 190, easing: easeOut });
      fade.onfinish = () => previous.remove();
    }
    screen.href = fullSize.href = view.href;
    caption.textContent = view.dataset.caption;
  });
}

const glyphs = document.querySelectorAll(".pixels g");
const tasks = [...document.querySelectorAll(".questions details")];
for (const details of document.querySelectorAll("details")) {
  const answer = details.querySelector("p");
  let motion;
  details.querySelector("summary").addEventListener("click", (event) => {
    const opening = !details.open || details.classList.contains("closing");
    if (tasks.includes(details)) {
      const active = opening ? details : tasks.find(task => task !== details && task.open && !task.classList.contains("closing"));
      glyphs.forEach((glyph, i) => glyph.classList.toggle("active", tasks[i] === active));
    }
    const height = details.open ? answer.getBoundingClientRect().height : 0;
    const opacity = height ? getComputedStyle(answer).opacity : 0;
    if (motion) {
      motion.onfinish = null;
      motion.cancel();
    }
    details.classList.remove("closing");
    if (!event.detail || reducedMotion.matches || !answer.animate) {
      if (opening && details.open) event.preventDefault();
      return;
    }
    event.preventDefault();
    details.open = true;
    details.classList.toggle("closing", !opening);
    motion = answer.animate([
      { height: height + "px", opacity },
      { height: (opening ? answer.scrollHeight : 0) + "px", opacity: opening ? 1 : 0 }
    ], { duration: 220, easing: easeOut, fill: "both" });
    motion.onfinish = () => {
      details.open = opening;
      details.classList.remove("closing");
      motion.cancel();
      motion = null;
    };
  });
}

const preview = document.querySelector(".preview");
if (typeof preview.showModal === "function") {
  const slides = [...document.querySelectorAll(".views a, .screen[data-title]")];
  const stage = preview.querySelector(".stage");
  const zoom = preview.querySelector("[data-zoom]");
  const title = preview.querySelector(".controls span");
  let image, index;

  function toggleZoom(event) {
    if (zoom.disabled) return;
    const before = image.getBoundingClientRect();
    const zoomed = !preview.classList.contains("zoomed");
    const x = event.target === image ? event.offsetX / image.width : .5;
    const y = event.target === image ? event.offsetY / image.height : .5;
    preview.classList.toggle("zoomed", zoomed);
    zoom.setAttribute("aria-label", zoomed ? "Zoom out" : "Zoom in");
    if (zoomed) {
      stage.scrollLeft = image.width * x - stage.clientWidth / 2;
      stage.scrollTop = image.height * y - stage.clientHeight / 2;
    }
    if (event.detail && !reducedMotion.matches && image.animate) {
      const after = image.getBoundingClientRect();
      const from = `translate(${before.x - after.x}px, ${before.y - after.y}px) scale(${before.width / after.width})`;
      image.animate({ transform: [from, "none"] },
        { duration: 210, easing: easeOut });
    }
  }

  async function showSlide(next) {
    index = (next + slides.length) % slides.length;
    const slide = slides[index];
    zoom.disabled = true;
    const target = new Image();
    target.alt = slide.dataset.alt || slide.querySelector("img").alt;
    target.src = slide.href;
    try {
      await target.decode();
    } catch {
      if (slide === slides[index]) {
        stage.textContent = "Could not load this image.";
        title.textContent = "";
      }
      return;
    }
    if (slide !== slides[index]) return;
    preview.classList.remove("zoomed");
    zoom.setAttribute("aria-label", "Zoom in");
    image = target;
    stage.replaceChildren(image);
    zoom.disabled = false;
    title.textContent = slide.dataset.title || slide.textContent;
  }

  for (const link of [fullSize, ...document.querySelectorAll(".screen")]) {
    link.setAttribute("aria-haspopup", "dialog");
    link.addEventListener("click", (event) => {
      if (event.metaKey || event.ctrlKey || event.altKey || event.shiftKey) return;
      event.preventDefault();
      stage.replaceChildren();
      title.textContent = "";
      showSlide(slides.findIndex(slide => slide.href === link.href));
      preview.showModal();
    });
  }

  preview.querySelector("[data-prev]").onclick = () => showSlide(index - 1);
  preview.querySelector("[data-next]").onclick = () => showSlide(index + 1);
  preview.querySelector("[data-close]").onclick = () => preview.close();
  zoom.onclick = toggleZoom;
  let start;
  stage.addEventListener("touchstart", (event) => {
    start = !preview.classList.contains("zoomed") && event.touches.length === 1 ? event.touches[0] : null;
  }, { passive: true });
  stage.addEventListener("touchend", (event) => {
    if (!start) return;
    const end = event.changedTouches[0];
    const dx = end.clientX - start.clientX;
    if (Math.abs(dx) > 48 && Math.abs(dx) > Math.abs(end.clientY - start.clientY) * 2) {
      showSlide(index + (dx < 0 ? 1 : -1));
    }
    start = null;
  });
  preview.addEventListener("click", (event) => {
    if (event.target === image) toggleZoom(event);
    if (event.target === preview || event.target === stage) preview.close();
  });
  preview.addEventListener("keydown", (event) => {
    if (event.key === "ArrowRight" || event.key === "ArrowLeft") {
      event.preventDefault();
      showSlide(index + (event.key === "ArrowRight" ? 1 : -1));
    }
  });
}

for (const button of document.querySelectorAll("button[data-copy]")) {
  button.hidden = false;
  const command = button.previousElementSibling;
  const status = document.createElement("span");
  status.setAttribute("role", "status");
  button.after(status);
  let timer;
  button.addEventListener("click", async () => {
    clearTimeout(timer);
    try {
      await navigator.clipboard.writeText(command.textContent);
      status.textContent = "Copied";
    } catch {
      window.getSelection()?.selectAllChildren(command);
      status.textContent = "Select and copy the command";
    }
    timer = setTimeout(() => { status.textContent = ""; }, 2200);
  });
}
