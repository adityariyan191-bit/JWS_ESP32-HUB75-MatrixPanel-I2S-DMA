---
name: responsive-ui-audit
description: >-
  Use whenever creating or modifying any page, component, or layout in web_app/frontend/ or Android_app/lib/pages/ to verify full-screen framing, zero overlapping elements, zero horizontal overflow, and professional polish across phone, tablet, laptop, and desktop viewports.
---

# Responsive Multi-Device & Full-Screen UI Audit Skill

## Viewport Matrix
| Device Class | Web Viewport | Android Test Size |
| :--- | :--- | :--- |
| Smartphone Compact | `360x800` | `360x780` |
| Tablet / Small Laptop | `768x1024` | `1024x768` |
| Laptop Standard | `1366x768` | — |
| Desktop Full-Screen | `1920x1080` | — |

## Web Verification Steps
1. Build production web (`cd web_app && npm run build`).
2. Start local server (`npm start` on `127.0.0.1:4000`) and run headless browser audit across all 4 viewports and all tabs (`landing`, `downloads`, `pricing`, `sync`, `admin`):
   - Assert `document.documentElement.scrollWidth <= window.innerWidth` (no horizontal overflow).
   - Assert shell spans full viewport height (`document.body.scrollHeight >= window.innerHeight` or flex container `>= innerHeight`).
   - Assert zero bounding-box overlap between sibling interactive controls/cards and zero text clipping outside containers.
3. Verify both Light and Dark themes preserve readable contrast (`#FDBA21` Amber + `#F8FAFC`/`#0F172A` Slate).

## Android Flutter Verification Steps
1. Run `flutter test --no-pub` including multi-size widget rendering (`360x780` and `1024x768`) across every page in `Android_app/lib/pages/`.
2. Confirm zero `RenderFlex overflowed` exceptions in test logs.
