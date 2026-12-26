# Closed Circle — Night Watch

A standalone six-person deduction game at an island weather station. Download ClosedCircle-Windows from a successful GitHub Actions run, extract the archive and launch ClosedCircle.exe. Or import project.godot with Godot 4.4.1 and press F5.

## Choose a mode

**Night Watch** gives the six residents three simulated minutes before radio contact. Social disputes can escalate or resolve. A resident attempting an attack must acquire equipment, reach the rival and negotiate the risk of witnesses. If someone dies, search the four downstairs records, question survivors and compare enamel and stamp before voting. Rescue all cancels active plans. The six-person cast, motive and badge puzzle are still fixed.

**Peaceful sandbox** continues without the attack system or the deadline. Residents can organize activities, elect a leader, make protection pacts and build relationships. Proposals can fail if equipment or participants are absent. Music and events are represented through simulation and dialogue, without recorded audio.

## Operator controls

Select a crew member and choose Inspect to see their plan, needs, scores, relationships, inventory and memories. Society lists groups and recent attendance outcomes. Both dialogs pause the simulation. Use Pause / play or Space to resume. Switch floor or Tab shows the upper deck. The upper deck includes a studio, roof terrace, bunks and radio room. Power controls the lift and library lighting. Click a downstairs door to toggle it, right-click to lock or unlock, or drag furniture within its room. Call meeting summons the crew. Save and Load use a separate v4 checkpoint, preserving earlier saves in place.

Offline by default. If DEEPSEEK_API_KEY and DEEPSEEK_MODEL are present, an optional toggle enables paid dialogue at api.deepseek.com using personality and up to five recent in-game memories. Requests can incur fees. Loading a game resets the toggle. Never commit a key.

Run godot --headless --script check.gd for the seeded case tests. The Windows executable is unsigned.
