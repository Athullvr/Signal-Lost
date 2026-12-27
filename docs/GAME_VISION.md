# Signal Lost game vision

*Darkness separates you. Survival brings you together.*

Signal Lost is a top-down cooperative survival horror game about getting a crew out of a place it barely understands. Players survive through cooperation, awareness, and trust. Limited light, an unfamiliar route, and the possibility of being separated make choosing when to act as important as where to go.

## Design pillars

| Pillar | What it means for the player |
| --- | --- |
| Atmospheric horror | Darkness limits information. Spatial audio, traces of past activity, and intermittent lighting suggest danger beyond the visible space. |
| Cooperative survival | Players share a fragment target, work relay pads together, and choose when to risk a rescue. |
| Replayability | Procedural layouts change routes and encounters. Noise, sight lines, and shortcut changes reward paying attention each round. |
| Accessible multiplayer | Friends can host and join directly on local networks. Desktop and Android controls express the same actions. |
| Efficient engineering | Small network messages leave room for responsive motion and reliable objectives on shared Wi-Fi. Play quality, synchronization, and authority constrain bandwidth savings. |

## The expedition

The implemented loop is to explore, repair terminals or operate a relay, survive the Hunter, and extract before the clock expires. The flashlight reveals nearby threats at the cost of battery. Sprinting saves time and generates noise. Capture gives the team a limited chance to bring someone back, and the relay rewards two players coordinating their holds. Solo Practice provides a way to learn the map rules and controls. [Gameplay guide](GAMEPLAY_GUIDE.md).

The visual direction uses an overhead camera, localized light, recognizable silhouettes, and peripheral status information. Darkness creates uncertainty while the flashlight, environmental landmarks, and positional sound help players decide where to go. Layouts should feel coherent as places as well as produce varied routes. Shortcuts preserve access to required objectives, captives, and extraction. All three environments—The Containment Facility, The Forgotten Bunker, and The Hollow Woods—are available in multiplayer and Solo Practice.

## Access and direction

The long-term goal is an atmospheric game friends can play across platforms over local networks, without requiring a dedicated server or a constant internet connection. The current preview implements direct-IP multiplayer and shared desktop and touch controls. Physical device validation and mixed-platform playtesting are upcoming gates.

Versioned releases and community feedback should guide new environments, control refinements, and carefully tested changes to the expedition loop. v0.9.1 opens all three maps for cross-platform playtesting ahead of v1.0.0 acceptance. Additional environments and improvements remain exploratory. [Roadmap](ROADMAP.md).
