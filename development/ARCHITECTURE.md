# Running a watch
main.gd handles rendering, input and optional network dialogue. core/Simulation.gd runs without a window, at 20 fixed steps per simulated second. WorldState owns the authoritative data and event journal. The movement grid is a derived cache. Checkpoint serializes the authoritative state, including random state and pending actions. Online requests are discarded on load.

Mind owns traits, emotions, memory confidence and beliefs. Planner scores needs, commits to goals and expands prerequisite chains. Simulation advances the plans and social interactions. Navigation and Perception handle geometry. Actions checks proximity, eligibility and ownership and manages pending work. A private observation is distinct from the objective journal. Navigation uses actual geometry for path safety. This is not a security boundary between scripts.

Offline replay uses a seed and ordered operator inputs at fixed frame numbers. Real-time pauses and speed do not alter simulated time. Network output is outside deterministic replay.
