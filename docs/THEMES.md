# Making a theme (iPhone Duo)

A theme is one JSON file. Start from [duo-theme-example.json](duo-theme-example.json).

## Loading it

In the split layout: **gear → Import theme → Files** or **Web link (https)**. The theme is shown
on the controller first; you can press the buttons to try it, and nothing is sent to the PC.
**Apply** keeps it, **Cancel** goes back. One imported theme is kept: applying another replaces it.

A web link must give the file itself. On GitHub use the file's **Raw** address.

## What's in the file

| Key | Needed | Meaning |
| --- | --- | --- |
| `version` | yes | `1` |
| `name` | yes | 1 to 40 characters |
| `colors` | no | any of the six below |
| `seeThrough` | no | 0 solid to 1 see-through (at most 0.9 is used). Default 0.34 |
| `cornerRoundness` | no | 0 square to 1 fully round. Left out, the default shapes |
| `backgroundImage` | no | a PNG or JPEG in base64 |

Colours are written `#RRGGBB`, or `#RRGGBBAA` where `AA` is how solid it is (`FF` solid).

| Colour | Used for |
| --- | --- |
| `background` | behind the controls, when there is no picture |
| `button` | fill of buttons, sticks, d-pad, mouse pad and keys |
| `border` | outlines, stick knobs, the word MOUSE |
| `accent` | Guide, frame rate, anything switched on |
| `text` | labels and icons |
| `pressed` | a button while held |

A colour you leave out comes from the default theme. A, B, X, Y, Disconnect and warnings keep their
own colours (darkened on light buttons). The sticks and face buttons' layout doesn't change; sticks
stay round.

## Background picture

It fills the lower half and is cropped, not stretched (about 3:2 landscape works well). Make the
base64 text and paste it between quotes, on one line:

```bash
base64 -w0 picture.jpg     # Linux
base64 -i picture.jpg      # macOS
```

## Limits

- The whole file: **4 MB**, so a picture of roughly 3 MB at most.
- The picture: 4096 × 4096 pixels at most; it is scaled down to 2048 on the longer side.
- A file that is broken or over a limit is refused with a message; nothing changes.
