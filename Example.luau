local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Nyxway = require(ReplicatedStorage:WaitForChild("Nyxway"))

local Character = script.Parent
local Humanoid = Character:WaitForChild("Humanoid")
Character:WaitForChild("HumanoidRootPart")
local Goal = workspace:WaitForChild("Goal")

local Path = Nyxway.new(Character, { Costs = { Kill = math.huge } })

RunService:BindToRenderStep("Nyxway", Enum.RenderPriority.Character.Value, function()
	local State, Heading, Jump = Path:Step(Goal.Position)
	Humanoid:Move(Heading)
	if Jump then
		Humanoid.Jump = true
	end
	if State == "End" or State == "NoPath" or State == "Stopped" then
		RunService:UnbindFromRenderStep("Nyxway")
		Path:Destroy()
		print(State)
	end
end)
