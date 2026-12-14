# App icon

`make-icon.swift` draws the icon in code: a dark video screen with a white subtitle line and,
right under it, a glowing yellow translated line ("under-title").

Regenerate:

```bash
swift design/make-icon.swift design/icon-1024.png && sips -z 1024 1024 design/icon-1024.png
mkdir -p build/AppIcon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s design/icon-1024.png --out build/AppIcon.iconset/icon_${s}x${s}.png
  sips -z $((s*2)) $((s*2)) design/icon-1024.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png
done
iconutil -c icns build/AppIcon.iconset -o design/AppIcon.icns
```
