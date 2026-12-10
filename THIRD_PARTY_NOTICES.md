# Third-party notices

RendaX is released under the MIT License (see [LICENSE](LICENSE)).
This file lists the third-party work that RendaX is built with or derived from.

## Godot Engine

The RendaX APK is built with Godot Engine 4.7.2 and contains the engine runtime.

This game uses Godot Engine, available under the following license:

```
Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md).
Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

Godot Engine itself includes third-party components.
Their licenses are listed at <https://godotengine.org/license>.

## OpenTaiko and its predecessors

Parts of the gameplay logic follow OpenTaiko:

- `src/view/se_rule.gd` — the rule that picks the caption shown under each note is a GDScript re-implementation that follows the structure of the corresponding routine in OpenTaiko.
- `src/play/rules.gd` and `src/play/branch_evaluator.gd` — soul gauge and branch formulas and constants.

OpenTaiko is available under the following license:

```
MIT License

Copyright (c) 2021 0auBSQ

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

OpenTaiko is in turn derived from earlier projects, and the routine mentioned above comes from that lineage. OpenTaiko ships their notices in the `OpenTaiko/Licenses` folder of its repository (<https://github.com/0auBSQ/OpenTaiko/tree/main/OpenTaiko/Licenses>):

- TJAPlayer3 (`TJAPlayer3-f.txt`, `TJAPlayer3-Extended.txt`) — MIT License, with the same permission notice as printed above and this copyright notice:

  ```
  Copyright (c) 2017 J.MIR
  ```

- DTXMania (`dtxmania.txt`) — an MIT-style licence written in Japanese, with this copyright notice:

  ```
  Copyright (C) 2000 2013 DTXMania Group
  ```

  The full Japanese text is in the file named above.

## GUT (Godot Unit Test)

The test suite uses GUT 9.7.1, included under `addons/gut/`. It is a development dependency only and is not part of the APK.
GUT is MIT-licensed; see `addons/gut/LICENSE.md`. The fonts bundled with GUT carry their own licenses; see `addons/gut/fonts/`.

## Fonts

RendaX does not ship any font files in the APK. At runtime it uses the fonts installed on the device.
The text in the built-in skin images was rendered with Noto Sans CJK JP (SIL Open Font License 1.1) by `tools/default_skin.py`.
