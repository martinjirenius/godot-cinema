# Cinema

Camera moves and cutscenes for Godot 4.7, shared by Martin's projects (Dual Horizon, the Nature
Kit's camp lab). Nothing in it knows about any particular game or world: a cut is a director,
a camera and shots on paths.

## Add it to a project

The repo root *is* the addon, so add it as a submodule at `addons/cinema`:

```sh
git submodule add https://github.com/martinjirenius/godot-cinema addons/cinema
git submodule update --init   # after cloning a project that has it
```

Then enable **Cinema** under Project Settings > Plugins.

## Use it

Add a `CinemaDirector` with your camera and `CinemaShot` children: each shot is a Path3D the
camera rides over `length` seconds, looking at its `target`, with a field of view, an ease and
depth of field that can hold a subject (`focus_on`) sharp. Scrub the director's `time` and watch
through the camera (tick Preview on it in the 3D view). Key `time` in an AnimationPlayer next to
anything else (time of day, weather, poses, a title), set it as the director's `animation` and
`clip`, and scrubbing that animation previews the whole cut.

The **Cinema** panel (bottom dock) shows the scene's cut the way the audience sees it, at 16:9
with its dips and dissolves: scrub its bar, click a shot to jump to its still, press Play to run
it with everything keyed alongside. Each shot can also:

- **come in** with a cut, a dip (to black or any `fade_color`) or a dissolve from the shot before
  (`transition`, `transition_time`); the director's `end_fade` dips out at the end;
- **track** a subject: `follow` carries the whole rig with a moving node (`follow_turn` turns it
  too), `framing` puts the target off centre (on a third), and `aim_lag` lets the operator trail
  it a little while it plays;
- be **handheld**: `shake` 0..1 is slow drift and bob like a person holding the camera
  (`shake_rate`, `shake_seed`), the same on every play and scrub so stills match the cut;
- lean into a Dutch angle (`roll`).

**Cutscenes in split screen.** Tick the director's `takeover` and list the players' SubViewports
in `views`: `play()` blends from the split screen into the cut, full screen, pauses the players'
views while it covers them (so the cut costs one view, not three), and blends back at its end
(`blend_in`, `blend_out`, signals `took_over` and `finished`).

## Stills and recordings

`tools/render_shots.gd` renders each shot's still (at its `still` moment). If the scene's root
has a `settled() -> bool` method, it waits for that first (a streamed world loading, say).

```sh
godot --path . --resolution 1920x1080 --script res://addons/cinema/tools/render_shots.gd \
    -- --scene=res://my/trailer.tscn --out=/tmp/stills [--shots=1,3] [--settle=24]
godot --path . --write-movie cut.avi --fixed-fps 30 res://my/trailer.tscn -- --play-cut
```

## What's in it

| File | What |
|---|---|
| `cinema_director.gd` | `CinemaDirector`: plays its shots through one camera, scrubbable in the editor, drives or is driven by an AnimationPlayer; dips, dissolves, end fade; `takeover` for full-screen cutscenes over split screen. |
| `cinema_shot.gd` | `CinemaShot`: one camera move: a Path3D, a target, fov, ease, depth of field, tracking, handheld, roll, how it comes in, the still's moment. |
| `cinema_cut_screen.gd` | `CinemaCutScreen`: what the director puts on screen besides its camera. |
| `editor/` | The Cinema panel and the shot camera gizmos (loaded by `plugin.gd`). |
| `tools/render_shots.gd` | Stills of every shot. |
| `test/cinema_test.gd` | Headless checks, run by CI. Prints CINEMA OK. |

## Rules

Godot 4.7, static types everywhere, at most 500 lines per script, every script opens with its
`class_name` and a `##` doc comment. No game assets here.

```sh
godot --headless --path . --fixed-fps 60 --script res://addons/cinema/test/cinema_test.gd   # CINEMA OK
```
