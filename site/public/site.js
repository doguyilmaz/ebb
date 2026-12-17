const tour = document.querySelector("#tour");
const screen = tour.querySelector(".screen");
const caption = tour.querySelector("figcaption span");
const fullSize = tour.querySelector("figcaption a");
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
    screen.replaceChildren(image);
    screen.href = fullSize.href = view.href;
    caption.textContent = view.dataset.caption;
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
