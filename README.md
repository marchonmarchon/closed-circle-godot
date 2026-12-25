# Closed Circle — Godot 0.4 development

Independent four-character simulation prototype. The original browser project is unchanged. Open project.godot in Godot 4.4.1 and press F5, or download the Windows artifact from a successful Actions run.

Characters have distinct social drives, routine destinations, hunger, relationships, bounded speech memories and timestamped auditory observations. Hearing uses straight-line wall and door occlusion; furniture blocks vision but not speech. Navigation uses grid A* and basic separation, not full physics.

Optional dialogue: set DEEPSEEK_API_KEY and DEEPSEEK_MODEL in the launching process environment. The game sends personality and up to five recent in-game memories to api.deepseek.com only when both variables are set. Requests are asynchronous, limited to one in flight, and discarded if the participants are no longer visible or a checkpoint was restored. Offline dialogue works without credentials. Never commit API keys. Model-driven strategic decisions are not implemented.

Checkpoints preserve positions, furniture, social needs and observations but not exact routes or RNG state. Version 0.4 uses a separate save file. Murder mysteries, trials and full collision physics remain pending. CI performs compilation and a smoke test; interactive and behavioral verification remain separate.
