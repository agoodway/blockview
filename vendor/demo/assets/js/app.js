import "phoenix_html"
import { cardHooks } from "example_commerce/priv/static/card.mjs"
import "example_commerce/priv/static/card.css"
import { Socket } from "phoenix"
import { LiveSocket } from "phoenix_live_view"
import Sortable from "sortablejs"
import { blockViewHooks } from "block_view/priv/static/block_view.mjs"
import { interactiveHooks } from "block_view/priv/static/interactive.mjs"
import "block_view/priv/static/block_view.css"
import "block_view/priv/static/writing_blocks.css"
import "block_view/priv/static/interactive.css"
import { writingHooks } from "block_view/priv/static/writing.mjs"
import "block_view/priv/static/writing.css"
import "block_view/priv/static/layouts.css"
import "../css/app.css"
import "block_view/priv/static/open_margin.css"
import "block_view/priv/static/margin_controls.css"
import "block_view/priv/static/open_media.css"
import "block_view/priv/static/media_picker.css"
import "../css/journal.css"
import "../css/open_layouts.css"
import { Journal } from "./journal"
import { RevisionConfirm } from "./revision_confirm"
import "../css/playground.css"
import "../css/publications.css"
import "../css/revisions.css"
import "../css/writing_tools.css"
import { Playground, Profile, CopyJSON } from "./playground"

const csrfToken = document.querySelector("meta[name='csrf-token']").content
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: { _csrf_token: csrfToken },
  hooks: {
    ...blockViewHooks(Sortable), ...interactiveHooks(),
    ...writingHooks(), ...cardHooks(),
    RevisionConfirm, Journal, Playground, Profile, CopyJSON,
  },
})

liveSocket.connect()
window.liveSocket = liveSocket
