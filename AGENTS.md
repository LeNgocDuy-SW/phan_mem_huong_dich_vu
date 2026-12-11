# Project instructions

## Report writing skill

For Vietnamese reports and factual project documentation, read and use
`skills/clear-evidence-writing/SKILL.md`. Preserve verified results, dates,
source attribution, and untested limitations. The latest long report is built
from `.runtime/create_report_pdf.py` and the chapter expansion JSON files in
`docs/report_evidence_2026-12-10/`; its output is
`docs/Bao_Cao_Do_An_Bep_Nha_SOA_2026.pdf`. The Markdown/Word report dated
26/11/2026 is an older report, not the source of this PDF.

## Local design skill

For frontend design, redesign, UI polish, and visual review tasks in this project,
read and use `skills/design-taste-frontend/SKILL.md` (Taste Skill 2.5.1).
Read the references required there for the assets and techniques being used.
This skill is installed locally in `skills/`; this instruction makes it available
for this repository without a global Codex installation.

## Application context

This is a Vietnamese restaurant ordering application, with a Flutter frontend
in `frontend_flutter/` and FastAPI services in `services/`. Keep the existing
Flutter stack and working authentication, ordering, payment reconciliation,
kitchen workflow, inventory management, and demo controls.

Apply the skill's visual principles to native Flutter widgets. Its HTML/CSS
snippets and DOM layout checks do not directly verify Flutter canvas content;
report that limitation and verify Flutter layouts and behavior with appropriate
widget tests and actual rendered screenshots. Do not claim a browser check or
quality gate passed unless it actually ran successfully. Keep bundled skill files
unmodified and preserve image credits and licenses when using its assets.

Use Vietnamese text, the established restaurant identity, accessible controls,
responsive layouts, and reduced-motion support. Avoid inventing business facts
or introducing decorative effects that obstruct ordering.
