# Third-party notices

**As of 2026-11-29, the game uses no third-party assets or code.**

- **Engine:** [Godot Engine](https://godotengine.org) 4.7, MIT License. The game is a Godot project; Godot itself is not redistributed in this repository.
- **Models:** every vehicle, building, person, the mannequin and the equipment are built from simple shapes in this project's own scripts and scenes.
- **Textures:** none. Ground, road and grass patterns are drawn by this project's own shaders (`shaders/`).
- **Sound:** none from files. Every sound (clicks, door latch, KOLE crack, thud, engine, siren) is generated at runtime by `scripts/game/audio_manager.gd`.
- **Fonts:** Godot's built-in default font.
- **Concept art** in `art/concept/` was made for this project by its maintainer and is not used in the game.

Brands, services and places in the game are fictional (for example the "MORD" ambulance badge and the KOLE defibrillator).

Before adding any borrowed asset or code: check its licence is compatible, record it here (name, author, licence, link, where it is used), and keep GDScript-only add-ons (see `documentation/GAME_DESIGN.md`).
