# Inferrax UI

<!-- impeccable:product-schema 1 -->

## Platform

macOS on Apple silicon

## Stack

SwiftUI with bundled local servers for Inferrax (Rust and Metal) and llama.cpp (Gemma 3 text and image input).

## Users and purpose

People running local language models on a Mac should be able to chat and configure an API without working in a terminal. Opening the menu bar item brings up a resizable chat window that stays open across app switches.

## Capabilities and constraints

Support local model selection, downloads, context length and API configuration. Use the existing engine's text generation and streaming capabilities. Keep the app in a separate folder. Prepare for standalone distribution as a free, open-source project. The repository uses the MIT license. Model weights have separate terms.
