# Closed Circle — Night Watch

A standalone six-person deduction game at an island weather station. Download ClosedCircle-Windows from a successful GitHub Actions run, extract the archive and launch ClosedCircle.exe. Or import project.godot with Godot 4.4.1 and press F5.

Begin a watch. Select crew members, drag furniture, toggle doors and use Space to pause. Open doors if the briefing stalls. During the blackout the scene freezes. Search four rooms, compare evidence against the crew badges, question survivors and make one accusation. Save or load locally, or play another randomized case.

The case uses a shared premise and a two-clue deduction. The culprit and victim are selected from nearby visible pairs. All participants use routine, hunger and company goals. The incident is director-triggered, not a long-term plan by an AI. The browser edition is separate.

Offline by default. If DEEPSEEK_API_KEY and DEEPSEEK_MODEL are present, an optional toggle enables paid dialogue at api.deepseek.com using personality and up to five recent in-game memories. Requests can incur fees. Loading a game resets the toggle. Never commit a key.

Run godot --headless --script check.gd for the seeded case tests. The Windows executable is unsigned.
