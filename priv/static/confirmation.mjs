// LiveView leaves the overlay subtree untouched. Build the layout with the
// hook so its button order and styles stay in sync across asset reloads.
function prepare(dialog) {
  if (dialog.querySelector(".bv-confirm-page")) return
  dialog.classList.remove("bv-overlay")
  const heading = dialog.getAttribute("aria-labelledby") || dialog.id + "-heading"
  dialog.innerHTML = `
    <svg class="bv-confirm-page" width="44" height="50" viewBox="0 0 44 50" aria-hidden="true"
      fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round">
      <rect x="4" y="3" width="34" height="44" rx="5" fill="var(--bv-soft)" stroke="var(--bv-line)" />
      <path d="M11 12h14M11 18h20M11 32h20M11 38h12" stroke="var(--bv-control)" stroke-width="1.6" />
      <rect x="1" y="21" width="42" height="8" rx="2" fill="currentColor" fill-opacity=".16" stroke="none" />
      <path d="M2 25h40" stroke-width="2" />
      <path class="bv-confirm-restore" d="M8 20l-6 5 6 5" stroke-width="2" />
    </svg>
    <div><h3></h3><p></p></div>
    <footer>
      <button type="button" data-confirm></button>
      <button type="button" data-dismiss autofocus>Cancel</button>
    </footer>`
  dialog.querySelector("h3").id = heading
  dialog.querySelector("p").id = heading + "-detail"
  dialog.setAttribute("aria-labelledby", heading)
  dialog.setAttribute("aria-describedby", heading + "-detail")
}

// Keep the prompt local to its editor. The caller retains the original target
// while the dialog is open, even when LiveView patches the page behind it.
export function confirmAction(dialog, {title, detail, action, restore = false}) {
  if (dialog.open) return Promise.resolve(false)
  prepare(dialog)
  dialog.querySelector("h3").textContent = title
  dialog.querySelector("p").textContent = detail
  const accept = dialog.querySelector("[data-confirm]")
  accept.textContent = action
  dialog.toggleAttribute("data-restore", restore)
  return new Promise(resolve => {
    function finish(accepted) {
      dialog.onclick = dialog.oncancel = null
      dialog.close()
      resolve(accepted)
    }
    dialog.oncancel = event => {
      event.preventDefault()
      finish(false)
    }
    dialog.onclick = event => {
      if (event.target === accept) finish(true)
      else if (event.target.matches("[data-dismiss]")) finish(false)
      else if (event.target === dialog) {
        const box = dialog.getBoundingClientRect()
        if (event.clientX < box.left || event.clientX > box.right ||
            event.clientY < box.top || event.clientY > box.bottom) finish(false)
      }
    }
    dialog.showModal()
  })
}
