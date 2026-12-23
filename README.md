# SOLAMAR '99

A melancholic PS1/Dreamcast-style coastal walking simulator, crafted in Blender and Godot. This is the first game of the SOLAMAR '99 anthology.

## Details
- **Engine:** Godot 4.7 (GL Compatibility renderer)
- **Main scene:** `scenes/title_screen.tscn`
- **Scenes:** title screen, apartment, island, hospital ending, HUD, loading screen, retro overlay
- **Look:** custom PS1-style shaders in `shaders/` (post-processing, water, waterfall, sunset sky, CRT static, lighthouse beam, ECG monitor)
- **Autoloads:** `GameState`, `AudioManager` (in `scripts/autoload/`)

## Project layout
| Folder | Contents |
|---|---|
| `assets/` | audio, 3D models, textures |
| `scenes/` | Godot scenes |
| `scripts/` | game logic (`autoload`, `ui`, `world`) |
| `shaders/` | `.gdshader` effects |

## Running
1. Install Godot 4.7.
2. Open `project.godot` in the editor and press Play.

Compiled builds (`.exe`, `.pck`) and the `.godot/` cache are not included in the repo.

## Series
Sequel: [SOLAMAR: Verdun Viaggio](https://github.com/nxzqwx/SOLAMAR-Verdun-Viaggio).

[SOLAMAR: Cate Biani](https://github.com/nxzqwx/SOLAMAR-Cate-Biani) is only a tech demo, not a sequel.
