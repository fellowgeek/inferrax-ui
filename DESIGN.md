---
name: Inferrax UI
description: A native menu bar app with a centered chat window.
colors:
  ocean: "#1A6EED"
  night-blue: "#5EB8FF"
  ink-blue: "#0645A3"
  paper: "#FFFFFF"
  graphite: "#2F2F2F"
typography:
  greeting: {fontFamily: "SF Pro", fontSize: "32pt", fontWeight: 600, letterSpacing: "-0.9pt"}
  wordmark: {fontFamily: "SF Pro", fontSize: "16pt", fontWeight: 600, letterSpacing: "-0.45pt"}
  draft: {fontFamily: "SF Pro", fontSize: "16pt", fontWeight: 400}
  message: {fontFamily: "SF Pro", fontSize: "15pt", fontWeight: 400}
  status: {fontFamily: "SF Pro", fontSize: "12pt", fontWeight: 400}
rounded:
  control: "9pt"
  message: "17pt"
  composer: "22pt"
spacing:
  actions: "10pt"
  composer: "15pt"
  messages: "21pt"
  chat-inset: "34pt"
components:
  wordmark: {typography: "{typography.wordmark}"}
  toolbar-button: {width: "32pt", height: "32pt", rounded: "{rounded.control}"}
  composer: {backgroundColor: "{colors.paper}", rounded: "{rounded.composer}", padding: "{spacing.composer}", typography: "{typography.draft}"}
  composer-dark: {backgroundColor: "{colors.graphite}"}
  send: {backgroundColor: "{colors.ocean}", textColor: "{colors.paper}", size: "34pt"}
  user-message: {rounded: "{rounded.message}", padding: "11pt 16pt", typography: "{typography.message}"}
---

# Design System: Inferrax UI

## Overview

**Creative North Star: "A quiet workspace"**

The Inferrax monogram anchors the title bar. A short greeting sits above the bottom-aligned composer.

Once the conversation starts, the transcript takes that space. The composer stays below the messages, with model controls within reach.

**Key Characteristics**

- Full-width chat and responsive panel columns
- Blue linework on a neutral background
- Native macOS controls and SF Symbols

## Colors

Ocean tints the light interface. Night Blue brightens the mark and controls in dark mode. Keep Ocean for Send and the focused composer border in both appearances. Use Ink Blue for selected context presets in light mode and Night Blue in dark mode. Use SwiftUI primary for body text and `Color.detail` (73% primary) for hints, metadata and status.

## Typography

Use the system font. Reserve tight tracking for the greeting and wordmark. Use bold `title2` for panel headings and monospaced text for code, endpoints and API examples.

## Layout

The window opens at 840 × 650 pt and shrinks to 590 × 510 pt. Keep the 49 pt header and 43 pt status bar in place as content scrolls. Reserve 91 pt on the leading edge for the window controls. Keep 28 pt side margins as the window resizes. When the content area has at least 996 pt of width, place the model guide, system instructions or API examples beside the primary controls. Stack them below the controls in narrower windows.

## Elevation & Depth

Only the composer casts a custom shadow inside the window. Its border changes from 13% primary to 34% Ocean on focus. Use dividers and faint fills to group settings.

## Shapes

Use rounded rectangles for input and user messages and circles for Thinking and Send. Leave assistant replies unboxed.

## Components

- **Identity** — Reuse `Monogram` from `Identity.swift` as a template in the menu bar and in color beside the title.
- **Empty chat** — Show Browse models and Add folder until a model is available. Then center the greeting in the transcript area and keep the composer anchored above the status bar.
- **Composer** — Place the model and context on the left, Thinking and Send on the right. Show image attachments for compatible models. Disable Send when both text and attachments are empty and replace it with Stop during generation.
- **Snippets** — Keep indentation, horizontal scrolling, a language label and a copy action on each code block. Use syntax colors suited to the current appearance.
- **Navigation** — Keep history in a popover. Swap in the library or settings under the same header. Use a 176 pt Settings sidebar for General, Chat and Local API. Below 760 pt, move section navigation into the page heading as a menu. Keep Back to chat in the header. General includes the appearance override and login preference. Keep sampling controls together and hide them in greedy mode.
- **Status** — Pair the API indicator with its state in words. Show download progress in place of the local privacy label.
