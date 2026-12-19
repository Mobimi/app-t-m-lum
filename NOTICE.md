# NOTICE

MemoryLab is a modified fork of **Lara**:

- Upstream: https://github.com/rooootdev/lara
- Upstream commit used for this fork: `879e3fa`
- Upstream license: GNU Affero General Public License v3.0 (see `LICENSE`)

Changes made in this repository (2026-12-19):

- Rebranded app/display identity to MemoryLab and bundle ID `com.mobimi.memorylab`.
- Added `lara/kexploit/memctl.{h,m}`: launchd RemoteCall backend for `memorystatus_control`, jetsam limit/priority control, app-swap capability probe.
- Added the Memory tab (`lara/views/memory/MemoryView.swift`).
- Added CI build + release workflow and Vietnamese documentation.

The upstream project and its contributors do not endorse this fork. The
DarkSword exploit code and all third-party components remain under the terms
of their respective licenses/authors. This repository is distributed WITHOUT
ANY WARRANTY; see `LICENSE`.
