# The Way

- Read [CODEMAP.md](CODEMAP.md) first to find the right files.
- Any PR that adds, moves, renames or repurposes a script must update CODEMAP.md.
- Before every PR, run the warning check and fix all it finds, integer division above all, so that Jyve never sees them:
  `godot --headless -d --ignore-error-breaks --path . -s tools/warning_check.gd`. Where rounding down is meant, put
  `@warning_ignore("integer_division")` on the line above.
