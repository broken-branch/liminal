# Colors and glass

How Liminal picks its colors, what the glass styles set in Hyprland, and what glass costs in power. Part of [Liminal](../README.md).

## How the colors are chosen

Liminal reads four colors from the active theme (background, foreground,
accent, urgent) and the bar color the theme names, if it names one. It reads
them again whenever the theme changes.

| Style | Surface color | Text |
| --- | --- | --- |
| Solid | The theme's bar color, or its background | Dark or light, whichever contrasts more |
| Light glass | The lightest of the theme's bar, background and foreground, lightened if needed | Dark |
| Dark glass | The darkest of the three, darkened if needed | Light |
| Custom | The color you chose | Dark or light, whichever contrasts more |

Glass lets the desktop show through, so text has to stay readable over
whatever is behind it. Liminal works out the contrast against the worst case (a
bright backdrop behind dark glass, a black one behind light glass) and keeps
text at 4.5:1 or better, the WCAG AA level for body text. When a theme's
colors fall short it adjusts, in this order, and stops as soon as the text is
readable:

1. Makes the text lighter or darker.
2. Thickens the glass, up to 0.92 opacity.
3. Moves the tint further towards dark or light.
4. Uses pure black or white text.

A custom color is yours, so the order is different: after the first step
the text goes straight to pure black or white, then the glass is thickened,
and the color itself is moved only if all of that was not enough. Solid, it
is never moved: black or white text always reads on an opaque color. Glass
mostly needs thickening in mid-tones and saturated colors (a red, a mid
gray), where neither black nor white text survives the desktop showing
through; pale and dark colors hold at the opacity you ask for.

`omarchy-shell liminal status` lists what was adjusted under `adjusted`, and
the opacities in use under `opacity`.

## Glass settings

Blur, applied to Hyprland while a glass style is on. These are the values of
Omarchy's own glass preset:

| Setting | Value |
| --- | --- |
| Blur size | 4 |
| Blur passes | 2 |
| Brightness | 0.75 |
| Contrast | 1.0 |
| Noise | 0.01 |
| Vibrancy | 0.35 |
| Vibrancy darkness | 0.35 |
| Blur behind popups | On |
| Frame: blur where its opacity is above | 0.3 |
| Menus, notifications, prompts: blur where their opacity is above | 0.55 |

Opacity of each surface:

| Surface | Light glass | Dark glass | Solid |
| --- | --- | --- | --- |
| Frame, bar and popouts | 0.72 | 0.55 | 1.0 |
| Panels, menu, notifications | 0.78 | 0.62 | 1.0 |
| Dropdown lists, right-click menus | 0.94 | 0.94 | 1.0 |
| Password prompt, tooltips | 0.84 | 0.72 | 1.0 (tooltips 0.97) |
| Lock screen field | 0.86 | 0.82 | 1.0 |

Custom glass takes the opacity you give it for the frame, and the other
surfaces follow in the same steps: at 0.55 they are dark glass's, at 0.70
they are 0.75, 0.81, 0.88 and the same 0.94. It goes no lower than 0.35,
which is as thin as Hyprland still blurs behind.

Tint, on the theme the styles were tuned on (background `#17212b`, foreground `#cdd9e3`):

| Style | Tint | Text | Contrast, worst case |
| --- | --- | --- | --- |
| Solid | `#17212b` | `#cdd9e3` | 10.7:1 |
| Light glass | `#cdd9e3` | `#17212b` | 5.8:1 |
| Dark glass | `#17212b` | `#e0e7ee` (lightened) | 4.5:1 |

On other themes the tint follows the theme. Dark glass on a pale theme takes
the theme's dark text color as its tint; light glass on a dark theme takes its
light one. Where Hyprland renders in software and cannot blur, glass surfaces
are thickened to at least 0.9 opacity instead. Dropdown lists and right-click
menus open over the text of the panel they belong to, where nothing is blurred
behind them, so they are next to opaque in every style.

## What glass costs

Blur is redone whenever something behind the glass repaints, and the frame's
window covers the screen. Measured on a 16-inch laptop with integrated Radeon
890M graphics, on mains, from the processor's package power sensor, with the
animated background paused:

| Screen | Solid | Light glass | Dark glass |
| --- | --- | --- | --- |
| Still (empty workspace) | 4.1 W | 3.9 W | 3.9 W |
| Repainting (a terminal animating a spinner) | 8.2 W | 10.6 W | 10.6 W |

On a still screen glass costs nothing that can be measured. While the screen
repaints it costs about 2.4 W more than solid, 30% of what the processor and
graphics were drawing. That is what Solid on Battery is for.

To measure it on your own machine, unplugged for the battery's own reading
(the script reads an AMD graphics power sensor and pauses the background
with Omarchy's `owe`; on other hardware it needs its sensor path changed):

```bash
~/.config/omarchy/plugins/io.github.broken-branch.liminal/tests/measure-power.sh
```

It cycles the three styles for about six minutes and puts your style back.
