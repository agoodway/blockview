// Browser selections use UTF-16 offsets. Keep direction, including across tags.
export function selection(box) {
  const sel = window.getSelection()
  if (!box.contains(sel.anchorNode) || !box.contains(sel.focusNode)) return null
  function offset(node, index) {
    const range = document.createRange()
    range.selectNodeContents(box)
    range.setEnd(node, index)
    return range.toString().length
  }
  const anchor = offset(sel.anchorNode, sel.anchorOffset)
  const focus = offset(sel.focusNode, sel.focusOffset)
  return {anchor, focus, start: Math.min(anchor, focus), end: Math.max(anchor, focus)}
}

export function restore(box, anchor, focus = anchor) {
  function point(index) {
    const walker = document.createTreeWalker(box, NodeFilter.SHOW_TEXT)
    while (walker.nextNode()) {
      const node = walker.currentNode
      if (index <= node.length) return [node, index]
      index -= node.length
    }
    return [box, box.childNodes.length]
  }
  window.getSelection().setBaseAndExtent(...point(anchor), ...point(focus))
}

export const formats = {strong: "Bold", em: "Italic", u: "Underline", s: "Strikethrough", code: "Code"}
export const colors = ["pine", "cobalt", "plum", "brick", "ochre"]
const properties = ["link", "color", "highlight"]

export function validLink(value) {
  if (value.length > 2048 || /[\s\\]/.test(value)) return false
  const match = /^https:\/\/([^/?#]+)(.*)$/i.exec(value)
  if (!match || !/^(?:\[[\da-f:.]+\]|[a-z\d._~-]+)(?::\d+)?$/i.test(match[1])) return false
  if (/[^a-z\d._~!$&'()*+,;=:@%/?#-]|#.*#|%(?![\da-f]{2})/i.test(match[2])) return false
  try {
    const url = new URL(value)
    return !!url.hostname && !url.username && !url.password && url.port !== "0"
  } catch {
    return false
  }
}

function validMark(mark) {
  if (typeof mark !== "string") return false
  if (mark.startsWith("link:")) return validLink(mark.slice(5))
  return tags.includes(mark) || colors.some(color => mark === "color:" + color || mark === "highlight:" + color)
}

export function property(marks, key) {
  return marks.find(mark => mark.startsWith(key + ":"))?.slice(key.length + 1)
}

export function setProperties(parts, patch) {
  return parts.map(({text, marks}) => {
    const next = marks.filter(mark => !Object.hasOwn(patch, mark.split(":", 1)[0]))
    for (const [key, value] of Object.entries(patch)) {
      if (value) next.push(key + ":" + value)
    }
    return {text, marks: next}
  })
}

const tags = ["strong", "em", "code", "s", "u", "sup", "sub"]
export const runs = content => typeof content === "string" ? [{text: content, marks: []}] : content
export const plain = parts => parts.map(part => part.text).join("")

export function normalize(parts) {
  const result = []
  for (const {text, marks} of parts) {
    if (!text) continue
    const sorted = tags.filter(tag => marks.includes(tag))
    for (const key of properties) {
      const value = property(marks, key)
      if (value) sorted.push(key + ":" + value)
    }
    const prev = result.at(-1)
    if (prev && prev.marks.length === sorted.length && sorted.every((mark, i) => mark === prev.marks[i])) prev.text += text
    else result.push({text, marks: sorted})
  }
  return result.some(part => part.marks.length) ? result : plain(result)
}

export function slice(parts, from, to = Infinity) {
  let offset = 0
  const result = []
  for (const {text, marks} of parts) {
    const end = offset + text.length
    if (end > from && offset < to) {
      result.push({text: text.slice(Math.max(0, from - offset), to - offset), marks})
    }
    offset = end
  }
  return result
}

export function toggle(parts, tag) {
  const remove = parts.every(part => part.marks.includes(tag))
  const opposite = {sup: "sub", sub: "sup"}[tag]
  return parts.map(({text, marks}) => {
    const next = marks.filter(mark => mark !== tag && mark !== opposite)
    if (!remove) next.push(tag)
    return {text, marks: next}
  })
}

export function read(box) {
  const walker = document.createTreeWalker(box, NodeFilter.SHOW_TEXT)
  const parts = []
  while (walker.nextNode()) {
    const node = walker.currentNode
    const marks = []
    for (let el = node.parentElement; el !== box; el = el.parentElement) {
      if (tags.includes(el.localName)) marks.push(el.localName)
      for (const key of properties) {
        const value = el.getAttribute("data-bv-" + key)
        if (value) marks.push(key + ":" + value)
      }
    }
    parts.push({text: node.data, marks})
  }
  return parts
}

export function paint(box, content) {
  const fragment = document.createDocumentFragment()
  for (const {text, marks} of runs(content)) {
    if (!text) continue
    let parent = fragment
    for (const tag of tags) {
      if (marks.includes(tag)) parent = parent.appendChild(document.createElement(tag))
    }
    for (const key of properties) {
      const value = property(marks, key)
      if (value) {
        parent = parent.appendChild(document.createElement("span"))
        parent.setAttribute("data-bv-" + key, value)
      }
    }
    parent.append(text)
  }
  // Provide a caret line after a trailing newline without introducing an offset.
  if (fragment.textContent.endsWith("\n")) fragment.append(document.createElement("br"))
  box.replaceChildren(fragment)
}

export const mime = "application/x-block-view-inline+json"

export function pasted(data) {
  const text = data.getData("text/plain").replace(/\r\n?/g, "\n")
  const rich = data.getData(mime)
  return parseInlineRuns(rich, text) ?? runs(text)
}

function parseInlineRuns(rich, text) {
  if (!rich) return null
  try {
    const parts = JSON.parse(rich)
    if (Array.isArray(parts) && parts.length <= 10000 &&
        parts.every(part => typeof part?.text === "string" &&
          Array.isArray(part.marks) && part.marks.length <= tags.length + properties.length &&
          part.marks.every(validMark) &&
          !(part.marks.includes("sup") && part.marks.includes("sub")) &&
          new Set(part.marks.map(mark => mark.split(":", 1)[0])).size === part.marks.length) && plain(parts) === text) return parts
  } catch {
    return null
  }
  return null
}
