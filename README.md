# Nyxway (Beta)

Pathfinding for Roblox that walks, jumps, climbs trusses, jumps around walls and waits for platforms.

## Use

Put `Nyxway.luau` in ReplicatedStorage as a ModuleScript named `Nyxway`. [`Example.luau`](Example.luau) is a LocalScript for StarterCharacterScripts that walks the character to a part named `Goal` in Workspace.

```lua
local Nyxway = require(game:GetService("ReplicatedStorage").Nyxway)

local Path = Nyxway.new(Character, { Costs = { Kill = math.huge } })

RunService:BindToRenderStep("Nyxway", Enum.RenderPriority.Character.Value, function()
	local State, Heading, Jump = Path:Step(Goal)
	Humanoid:Move(Heading)
	if Jump then
		Humanoid.Jump = true
	end
end)
```

`Goal` is a Vector3. On a player character, call `Humanoid:Move` from `BindToRenderStep` as above, or the default controls override it.

Call `Path:Destroy()` when you are done.

| Option | Meaning |
|---|---|
| `Ignore` | Instance that raycasts skip |
| `Costs` | Cost per material name or `PathfindingModifier` label; `math.huge` means never touch it |

| State | Meaning |
|---|---|
| `Searching`, `Loading` | Working on a path |
| `Moving` | Following a path or timing a platform |
| `End` | Arrived |
| `NoPath` | No way found |
| `Stopped` | The character is dead or the path was destroyed |

Walk speed, jump power or jump height and gravity are read from the character and the place.

## Test results

Measured in Roblox Studio on courses built for this project. Nyxway was developed against these courses, so treat the numbers as a regression check and not as an independent benchmark.

- 44 walking and terrain courses: Nyxway 44, Roblox PathfindingService 41 (with a follower script written for this test).
- 23 obby stages, default settings, R6 and R15: 19 to 20.

| Setting | Stages passed of 23 |
|---|---|
| WalkSpeed 24 | 20 |
| JumpPower 70 | 22 |
| JumpHeight 7.2 | 19 |
| Gravity 100 | 21 |

## Limits

- A bar spinning on a pivot in the middle of the route is usually not passed (1 of 8 tries).
- A 6 stud wraparound and an 11 stud gap fail at default speed and jump power. A 10 stud gap passes only part of the time.
- A high JumpPower under a low ceiling can fail.
- Fading and moving platforms can fail, especially with low gravity.
- Kill parts are only avoided when listed in `Costs`.
- Wall hops, flicks and corner clips are not supported.
