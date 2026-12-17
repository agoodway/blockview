# Security Policy

## Supported versions

Security fixes are provided for the latest minor release of the `0.x` series.

| Version | Supported |
| --- | --- |
| 0.1.x | Yes |

## Reporting a vulnerability

Please do **not** report security vulnerabilities through public GitHub issues.

Instead, report them privately using [GitHub Security Advisories](https://github.com/agoodway/blockview/security/advisories/new) on this repository.

Include as much of the following as you can:

- A clear description of the vulnerability and affected component or block
- Steps to reproduce or a minimal proof of concept
- Expected impact (e.g., XSS, unauthorized document access, upload bypass)
- Any suggested fix or mitigation

We aim to acknowledge reports within 72 hours and coordinate a fix and disclosure timeline with you.

## Host security boundary

BlockView is a library embedded inside a host Phoenix application. Keep these responsibilities in mind when deploying:

- **Authorization:** BlockView does not authenticate users or authorize document reads, edits, publishes, or uploads. Always check permissions in your LiveView before dispatching `block_view:*` events, saving documents, or serving media URLs.
- **Trusted registries and renderers:** Only pass host-configured modules to `BlockView.Registry.new/1`, `theme`, and `renderers`. Never derive module names or atoms from user input or stored JSON.
- **Validation on load:** Always validate stored JSON with `BlockView.Codec.load/2` before passing it to `BlockView.Editor.new/3` or `BlockView.render/1`.
- **Media URLs and CSP:** Built-in media URL validation restricts URLs to HTTPS or safe root-relative paths, but browsers fetch external media directly. Configure appropriate Content Security Policy headers and upload authorization in the host application.
- **Demo application:** The Phoenix app in `vendor/demo` is a local development demo with no authentication and is not intended for untrusted production deployment without adding auth and storage hardening.
