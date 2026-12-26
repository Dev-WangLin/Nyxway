local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Terrain = workspace.Terrain
local Which = getgenv().PathTestFile or "Module.luau"
local Only = getgenv().PathTestOnly
local Seed = getgenv().PathTestSeed or 0
local Flat = Vector3.new(1, 0, 1)
local Earth, Rock, Sea = Enum.Material.Grass, Enum.Material.Rock, Enum.Material.Water

if getgenv().PathTest then
	getgenv().PathTest.Stop()
end
local Pathfinding = loadstring(game:HttpGet(`http://127.0.0.1:8791/{Which}?{os.clock()}`))()
local Here = Players.LocalPlayer.Character.HumanoidRootPart.Position
local Center = Vector3.new(math.round(Here.X / 4) * 4, 260, math.round(Here.Z / 4) * 4)
local Area = Region3.new(Center - Vector3.new(380, 130, 380), Center + Vector3.new(380, 100, 380)):ExpandToGrid(4)
local Sim, Rigs = Instance.new("Folder"), Instance.new("Folder")
Sim.Name, Sim.Parent = "PathSim", workspace
Rigs.Name, Rigs.Parent = "Rigs", Sim
local Test = { Results = {}, Count = 0, Running = true }
getgenv().PathTest = Test

function Test.Stop()
	Test.Running = false
	Sim:Destroy()
	Terrain:FillRegion(Area, 4, Enum.Material.Air)
end

local Origin
local function At(X, Y, Z)
	return Origin + Vector3.new(X, Y, Z)
end
local function Box(X, Y, Z, W, H, D, Turn, Class)
	local Part = Instance.new(Class or "Part")
	Part.Anchored, Part.Size = true, Vector3.new(W, H, D)
	Part.CFrame = CFrame.new(At(X, Y, Z)) * (Turn or CFrame.identity)
	Part.Color = Color3.fromHSV(math.random(), 0.3, 0.8)
	Part.Parent = Sim
	return Part
end
local function Ground(X, Z, W, D, Top)
	return Box(X, (Top or 0) - 2, Z, W, 4, D)
end
local function Tilt(Angle)
	return CFrame.Angles(math.rad(Angle), 0, 0)
end
local function Yaw(Angle)
	return CFrame.Angles(0, math.rad(Angle), 0)
end
local function Slope(X, Y, Z, W, Length, Angle)
	return Box(X, Y, Z, 1, 1, 1):Destroy() or (function()
		local Part = Box(X, Y, Z, W, 4, Length)
		Part.CFrame = CFrame.new(At(X, Y, Z)) * Tilt(Angle) * CFrame.new(0, -2, -Length / 2)
		return Part
	end)()
end
local function Banks()
	Ground(0, 37, 90, 26)
	Ground(0, -37, 90, 26)
end
local function Ravine()
	Banks()
	Ground(0, 0, 90, 70, -50)
	local Length = 50 / math.sin(math.rad(60))
	for _, Side in { 1, -1 } do
		local Ramp = Box(0, 0, 0, 90, 4, Length)
		Ramp.CFrame = CFrame.new(At(0, -25, Side * 9.6)) * Tilt(Side * -60) * CFrame.new(0, -2, 0)
	end
end

local Courses = {
	{ "Flat", function() Ground(0, 0, 90, 90) end, Most = 84 },
	{ "Bridge", function() Ravine() Box(14, -0.5, 0, 8, 1, 50) end, Most = 95, Floor = -3 },
	{ "BridgeFar", function() Ravine() Box(38, -0.5, 0, 6, 1, 50) end, Most = 134, Floor = -3 },
	{ "BridgeThin", function() Ravine() Box(11, -0.5, 0, 2, 1, 50) end, Most = 95, Floor = -3 },
	{ "BridgeRail", function() Ravine() Box(-13, -0.5, 0, 5, 1, 50) Box(-15.5, 1.5, 0, 0.5, 4, 50) Box(-10.5, 1.5, 0, 0.5, 4, 50) end, Most = 98, Floor = -3 },
	{ "BridgeTilt", function() Banks() Box(0, -0.5, 0, 3, 1, 62, Yaw(35)) end, Most = 113, Floor = -3 },
	{ "BridgePlank", function() Ravine() for Z = -24, 24, 2.4 do Box(6, -0.25, Z, 6, 0.5, 1.6) end end, Most = 92, Floor = -3 },
	{ "BridgeArch", function() Ravine() for Step = -12, 12 do Box(10, 6 * math.cos(Step / 12 * math.pi / 2) - 0.5, Step * 2.1, 6, 1, 2.2) end end, Most = 102, Floor = -3 },
	{ "EarthRavine", function()
		Terrain:FillBlock(CFrame.new(At(0, -26, 36)), Vector3.new(90, 52, 28), Earth)
		Terrain:FillBlock(CFrame.new(At(0, -26, -36)), Vector3.new(90, 52, 28), Earth)
		Terrain:FillBlock(CFrame.new(At(0, -50, 0)), Vector3.new(90, 8, 90), Rock)
		Terrain:FillWedge(CFrame.new(At(0, -26, 12)), Vector3.new(90, 44, 22), Rock)
		Terrain:FillWedge(CFrame.new(At(0, -26, -12)) * Yaw(180), Vector3.new(90, 44, 22), Rock)
		Box(-20, 0, 0, 6, 1, 50)
	end, Most = 105, Floor = -4 },
	{ "WallDoor", function() Ground(0, 0, 90, 90) Box(-24, 8, 0, 42, 16, 2) Box(24, 8, 0, 40, 16, 2) end, Most = 86 },
	{ "DoorTight", function() Ground(0, 0, 90, 90) Box(-22.3, 8, 0, 45.4, 16, 1) Box(24.4, 8, 0, 43, 16, 1) end, Most = 88 },
	{ "Maze", function() Ground(0, 0, 90, 90) for Row = -3, 3 do Box(if Row % 2 == 0 then 8 else -8, 8, Row * 10, 74, 16, 2) end end, Most = 480 },
	{ "Stairs", function() Ground(0, 0, 90, 90) for Step = 1, 14 do Box(0, Step * 0.75, 20 - Step * 2, 12, Step * 1.5, 2) end Box(0, 10.5, -26, 30, 21, 36) end, Goal = Vector3.new(0, 21, -40), Most = 95 },
	{ "HighSteps", function() Ground(0, 0, 90, 90) for Step = 1, 4 do Box(0, Step * 2.5, 20 - Step * 8, 90, Step * 5, 8) end Box(0, 10, -31, 90, 20, 22) end, Goal = Vector3.new(0, 20, -36), Most = 125 },
	{ "Ramp45", function() Ground(0, 0, 90, 90) Slope(0, 0, 25, 20, 40, 45) Box(0, 14.14, -20, 20, 28.28, 34) end, Goal = Vector3.new(0, 28.3, -34), Most = 96 },
	{ "Ramp60", function() Ground(0, 0, 90, 90) Slope(0, 0, 15, 20, 30, 60) Box(0, 12.99, -20, 20, 25.98, 40) end, Goal = Vector3.new(0, 26, -36), Most = 98 },
	{ "Steep75", function() Ground(0, 0, 90, 90) Slope(0, 0, 5, 90, 40, 75) Box(0, 19.3, -25, 90, 38.6, 39.3) end, Goal = Vector3.new(0, 38.6, -36), Most = 125 },
	{ "EarthSteep75", function()
		Terrain:FillBlock(CFrame.new(At(0, -6, 0)), Vector3.new(90, 12, 90), Earth)
		Terrain:FillWedge(CFrame.new(At(0, 14, 0)) * Yaw(180), Vector3.new(90, 28, 8), Rock)
		Terrain:FillBlock(CFrame.new(At(0, 14, -24)), Vector3.new(90, 28, 40), Rock)
	end, Goal = Vector3.new(0, 28, -36), Most = 120 },
	{ "Hill", function() Terrain:FillBlock(CFrame.new(At(0, -6, 0)), Vector3.new(90, 12, 90), Earth) Terrain:FillBall(At(0, -4, 0), 26, Rock) end, Most = 105 },
	{ "Hills", function()
		Terrain:FillBlock(CFrame.new(At(0, -6, 0)), Vector3.new(92, 12, 92), Earth)
		local Random = Random.new(Seed)
		for _, Ball in if Seed == 0 then { { -14, 14, 16 }, { 14, 10, 15 }, { 0, -14, 18 }, { 28, -14, 14 }, { -30, -8, 14 } } else (function()
			local Balls = {}
			for Index = 1, 8 do
				Balls[Index] = { Random:NextNumber(-36, 36), Random:NextNumber(-22, 22), Random:NextNumber(8, 18) }
			end
			return Balls
		end)() do
			Terrain:FillBall(At(Ball[1], -5, Ball[2]), Ball[3], Earth)
		end
	end, Most = 102 },
	{ "Gap7", function() Ground(0, 24, 90, 41) Ground(0, -24, 90, 41) end, Most = 92, Floor = -4 },
	{ "Fence4", function() Ground(0, 0, 90, 90) Box(0, 2, 0, 90, 4, 1) end, Most = 92 },
	{ "Truss", function() Ground(0, 0, 90, 90) Box(0, 15, -25, 90, 30, 40) Box(10, 15, -4, 2, 30, 2, nil, "TrussPart") end, Goal = Vector3.new(0, 30, -36), Most = 130 },
	{ "TwoFloors", function()
		Ground(0, 0, 90, 90)
		Box(0, 15.5, -10, 60, 1, 60)
		for Step = 1, 11 do Box(-36, Step * 0.725, 22 - Step * 2.5, 10, Step * 1.45, 2.5) end
		Box(-36, 8, -20, 10, 16, 30)
	end, Goal = Vector3.new(20, 16, 10), Most = 170 },
	{ "LowRoof", function() Ground(0, 0, 90, 90) Box(-10, 10, 0, 70, 12, 20) Box(-10, 2, -9, 0.2, 0.2, 0.2) Box(35, 10, 0, 20, 9, 20) end, Most = 110 },
	{ "DeadEnd", function() Ground(0, 0, 90, 90) Box(0, 8, -20, 50, 16, 2) Box(-24, 8, 0, 2, 16, 40) Box(24, 8, 0, 2, 16, 40) end, Most = 112 },
	{ "Lake", function()
		Ground(0, 0, 90, 90, -14)
		Terrain:FillBlock(CFrame.new(At(0, -6, 36)), Vector3.new(90, 12, 20), Earth)
		Terrain:FillBlock(CFrame.new(At(0, -6, -36)), Vector3.new(90, 12, 20), Earth)
		Terrain:FillBlock(CFrame.new(At(0, -8, 0)), Vector3.new(90, 12, 52), Sea)
	end, Most = 100 },
	{ "Forest", function()
		Ground(0, 0, 90, 90)
		local Random = Random.new(7 + Seed)
		for _ = 1, 70 do
			local X, Z = Random:NextNumber(-42, 42), Random:NextNumber(-34, 34)
			Box(X, 8, Z, Random:NextNumber(1, 7), 16, Random:NextNumber(1, 7), Yaw(Random:NextNumber(0, 90)))
		end
	end, Most = 105 },
	{ "TiltedHall", function() Ground(0, 0, 90, 90) Box(0, 8, 0, 100, 16, 2, Yaw(45)) Box(-8, 8, -8, 60, 16, 2, Yaw(45)) Box(-28, 8, 36, 20, 16, 2, Yaw(45)) end, Most = 150 },
	{ "DropDown", function() Ground(0, 0, 90, 90) Box(0, 15, 30, 90, 30, 30) end, From = Vector3.new(0, 30, 38), Most = 125 },
	{ "GateShuts", function()
		Ground(0, 0, 90, 90) Box(-27, 8, -5, 36, 16, 2) Box(12, 8, -5, 30, 16, 2) Box(43, 8, -5, 8, 16, 2)
		local Place = At(-6, 8, -5)
		task.delay(3, function()
			if Test.Running then
				local Gate = Box(0, 8, -5, 8, 16, 2)
				Gate.Position = Place
			end
		end)
	end, Most = 190 },
	{ "Island", function() Ground(0, 34, 90, 20) Ground(0, -36, 20, 14) end, Fails = true },
	{ "Ghost", function() Ground(0, 0, 90, 90) Box(0, 8, 0, 90, 16, 2).CanCollide = false end, Most = 84 },
	{ "WaterZone", function()
		Ground(0, 0, 90, 90)
		local Pool = Box(-10, 0, 0, 70, 6, 30)
		Pool.CanCollide, Pool.Transparency = false, 0.7
		local Modifier = Instance.new("PathfindingModifier")
		Modifier.Label, Modifier.Parent = "Water", Pool
	end, Most = 112 },
	{ "Rubble", function()
		Ground(0, 0, 90, 90)
		local Random = Random.new(3 + Seed)
		for _ = 1, 120 do
			local Size = Random:NextNumber(1, 9)
			local Part = Box(Random:NextNumber(-42, 42), Random:NextNumber(0, 2), Random:NextNumber(-32, 32), Size, Size, Size, CFrame.Angles(Random:NextNumber(0, 6), Random:NextNumber(0, 6), 0))
			Part.Shape = ({ Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Wedge })[Random:NextInteger(1, 4)]
		end
	end, Most = 105 },
	{ "Shove", function() Ground(0, 0, 90, 90) Box(-10, 8, 0, 70, 16, 2) end, Most = 175, Shove = Vector3.new(-30, 0, 8) },
	{ "Chase", function() Ground(0, 0, 90, 90) Box(-8, 8, 0, 74, 16, 2) end, Most = 330, Chase = true },
	{ "Crates", function() Ground(0, 0, 90, 90) Box(0, 10, -25, 90, 20, 40) for Step = 1, 3 do Box(-22 + Step * 7, Step * 2.5, -2.6, 4.5, Step * 5, 4.5) end end, Goal = Vector3.new(0, 20, -36), Most = 145 },
	{ "BridgeShut", function() Ravine() Box(14, -0.5, 0, 8, 1, 50) Box(14, 8, 0, 8.4, 18, 2) end, Most = 160 },
	{ "FromDeep", function() Ravine() Box(14, -0.5, 0, 8, 1, 50) end, From = Vector3.new(-30, -41, 0), Most = 130 },
	{ "Spiral", function() Ground(0, 0, 90, 90) Box(0, 14, -30, 8, 28, 8) for Step = 0, 26 do local Part = Box(0, 0, 0, 5, 1, 7) Part.CFrame = CFrame.new(At(0, Step + 0.5, -30)) * Yaw(Step * 24) * CFrame.new(0, 0, 8) end end, Goal = Vector3.new(0, 28, -30), Most = 260 },
	{ "Pit", function() Ground(0, 25, 90, 50) Ground(0, -45, 90, 10) Ground(-30, -20, 30, 40) Ground(30, -20, 30, 40) Box(0, -22, -20, 40, 4, 44) for _, X in { -16, 16 } do Box(X, -12, -20, 2, 20, 40) end Box(0, -12, 1, 32, 20, 2) Box(0, -12, -41, 32, 20, 2) end, Goal = Vector3.new(0, -20, -25), Most = 100 },
	{ "Sealed", function() Ground(0, 0, 90, 90) for _, Side in { -1, 1 } do Box(Side * 10, 8, -30, 2, 16, 22) Box(0, 8, -30 + Side * 10, 22, 16, 2) end end, Goal = Vector3.new(0, 0, -30), Fails = true },
	{ "Counter", function() Ground(0, 0, 90, 90) Box(0, 2, -40, 6, 6, 4) end, Most = 84 },
}

local function Rig(Position)
	local Model = Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R6)
	for _, Item in Model:GetDescendants() do
		if Item:IsA("LuaSourceContainer") then
			Item:Destroy()
		end
	end
	local Humanoid = Model:FindFirstChildOfClass("Humanoid")
	Humanoid.WalkSpeed, Humanoid.UseJumpPower, Humanoid.JumpPower, Humanoid.MaxSlopeAngle = 16.2, true, 50, 89
	Humanoid.BreakJointsOnDeath = false
	Model.PrimaryPart = Model.HumanoidRootPart
	Model:PivotTo(CFrame.new(Position + Vector3.new(0, 3.2, 0)))
	Model.Parent = Rigs
	return Model, Humanoid, Model.HumanoidRootPart
end

local function Walk(Course, Place, Result)
	local From, Goal = Place + (Course.From or Vector3.new(0, 0, 40)), Place + (Course.Goal or Vector3.new(0, 0, -40))
	local Model, Humanoid, Root = Rig(From)
	task.wait(0.8)
	local Path = Pathfinding.new(Model, { Ignore = Rigs, Costs = { Water = if Course[1] == "WaterZone" then math.huge else 1 } })
	local Began, Last, Length, Lowest, Asked, Before = os.clock(), Root.Position, 0, math.huge, 0, nil
	local State = "Searching"
	Result.Track = {}
	while Test.Running and os.clock() - Began < 45 do
		local Heading, Jump
		local Tick = os.clock()
		if Course.Chase then
			local Turn = math.min(Tick - Began, 12) * 0.4
			Goal = Place + Vector3.new(math.sin(Turn) * 25, 0, -25 - math.cos(Turn) * 12)
		end
		if Course.Shove and not Result.Shoved and Tick - Began > 3 then
			Result.Shoved = true
			Model:PivotTo(Root.CFrame + Course.Shove)
		end
		State, Heading, Jump = Path:Step(Goal)
		Result.StepMost = math.max(Result.StepMost or 0, (os.clock() - Tick) * 1000)
		if Path.Waypoints ~= Before then
			Before = Path.Waypoints
			if Before then
				Asked += 1
				Result.FoundAt = Result.FoundAt or os.clock() - Began
			end
		end
		if State == "End" and (not Course.Chase or Tick - Began > 12.5) or State == "NoPath" or State == "Stopped" then
			break
		end
		if getgenv().PathTestTrace == Course[1] then
			table.insert(Result.Trace or (function() Result.Trace = {} return Result.Trace end)(), { Root.Position - Place, Path.Index })
		end
		Humanoid:Move(Heading, false)
		if Jump and Humanoid.FloorMaterial ~= Enum.Material.Air then
			Humanoid.Jump = true
		end
		RunService.Heartbeat:Wait()
		Length += ((Root.Position - Last)).Magnitude
		Last = Root.Position
		Lowest = math.min(Lowest, Last.Y - 3 - Place.Y)
		if os.clock() - (Result.TrackAt or 0) > 0.25 then
			Result.TrackAt = os.clock()
			local Offset, Point = Last - Place, Path.Waypoints and Path.Waypoints[Path.Index]
			table.insert(Result.Track, `{math.round(Offset.X)},{math.round(Offset.Y - 3)},{math.round(Offset.Z)}{if Point and Point.Action ~= "Walk" then tostring(Point.Action):sub(1, 40) else ""}`)
		end
		if Lowest < -110 then
			State = "Fell"
			break
		end
	end
	Result.State, Result.Time, Result.Length, Result.Lowest, Result.Routes = State, os.clock() - Began, Length, Lowest, Asked
	Result.Away = (Root.Position - Vector3.yAxis * 3 - Goal).Magnitude
	Result.Seen = Path.Seen
	Result.Good = if Course.Fails then State == "NoPath" else State == "End" and Result.Away < 9 and Length <= Course.Most and Lowest >= (Course.Floor or -200)
	Path:Destroy()
	Model:Destroy()
end

local Total = 0
for Index, Course in Courses do
	if not Only or table.find(Only, Course[1]) then
		Total += 1
		local Place = Center + Vector3.new(((Index - 1) % 7 - 3) * 108, 0, ((Index - 1) // 7 - 3) * 108)
		Place = Vector3.new(math.round(Place.X / 4) * 4, Place.Y, math.round(Place.Z / 4) * 4)
		Origin = Place
		Course[2]()
		local Result = { Name = Course[1], Most = Course.Most }
		Test.Results[Course[1]] = Result
		Course.Place = Place
		task.delay(1.5, function()
			if getgenv().PathTestBench then
				return
			end
			local Ok, Err = pcall(Walk, Course, Place, Result)
			if not Ok then
				Result.State = Err
			end
			Test.Count += 1
		end)
	end
end
Test.Total = Total

function Test.City()
	Origin = Center + Vector3.new(0, 300, 0)
	local City, Lines = Random.new(5 + Seed), {}
	local Trips = { { 0, 350, 0, -350 }, { -350, 300, 300, -300 }, { 200, 100, 200, -100 }, { -100, 60, -60, -60 }, { 350, 350, -350, 340 }, { 0, 200, 60, 90 } }
	Box(0, -2, 195, 800, 4, 370)
	Box(0, -2, -195, 800, 4, 370)
	Box(0, -60, 0, 800, 4, 800)
	Box(120, -0.5, 0, 8, 1, 30)
	Box(-260, -0.5, 0, 3, 1, 30)
	for _ = 1, 260 do
		local X, Z = City:NextNumber(-390, 390), City:NextNumber(-370, 370)
		local Clear = math.abs(Z) > 45
		for _, Trip in Trips do
			Clear = Clear and math.max(math.abs(X - Trip[1]), math.abs(Z - Trip[2])) > 36 and math.max(math.abs(X - Trip[3]), math.abs(Z - Trip[4])) > 36
		end
		if Clear then
			Box(X, 15, Z, City:NextNumber(5, 45), 30, City:NextNumber(5, 45), Yaw(City:NextInteger(0, 3) * 30))
		end
	end
	for _, Trip in Trips do
		local From, Goal = At(Trip[1], 0, Trip[2]), At(Trip[3], 0, Trip[4])
		local Model = Rig(From)
		Model.PrimaryPart.Anchored = true
		local Path = Pathfinding.new(Model, { Ignore = Rigs })
		local Began, Frames, Slow = os.clock(), 0, 0
		local Watch = RunService.Heartbeat:Connect(function(Delta)
			Frames += 1
			Slow = math.max(Slow, Delta)
		end)
		local Points = Path:Compute(From, Goal)
		local Took, Length, Low = os.clock() - Began, 0, 0
		Watch:Disconnect()
		for Index = 2, Points and #Points or 0 do
			Length += (Points[Index].Position - Points[Index - 1].Position).Magnitude
			Low = math.min(Low, Points[Index].Position.Y - Origin.Y)
		end
		table.insert(Lines, string.format("straight %.0f len %.0f low %.0f took %.2fs frames %d slowest %.0fms seen %s", (Goal - From).Magnitude, Length, Low, Took, Frames, Slow * 1000, tostring(Path.Seen)))
		Model:Destroy()
	end
	return Lines
end

function Test.Bench()
	local Lines = {}
	for _, Course in Courses do
		if Course.Place then
			local From, Goal = Course.Place + (Course.From or Vector3.new(0, 0, 40)), Course.Place + (Course.Goal or Vector3.new(0, 0, -40))
			local Model = Rig(From)
			local Path = Pathfinding.new(Model, { Ignore = Rigs, Costs = { Water = if Course[1] == "WaterZone" then math.huge else 1 } })
			local Zones, Began = Path:GetZones(), os.clock()
			local Spots = Path:Search(From, Goal, Zones, 1, function() return true end)
			local Found = os.clock()
			local Points = Spots and Path:Smooth(Spots, Zones, function() return true end)
			local Done, Length = os.clock(), 0
			for Index = 2, Points and #Points or 0 do
				Length += (Points[Index].Position - Points[Index - 1].Position).Magnitude
			end
			table.insert(Lines, string.format("%-12s search %.1fms smooth %.1fms seen %d points %d len %.0f/%s", Course[1], (Found - Began) * 1000, (Done - Found) * 1000, Path.Seen, Points and #Points or 0, Length, tostring(Course.Most)))
			Model:Destroy()
			task.wait()
		end
	end
	return Lines
end

function Test.Show()
	local Lines, Good = {}, 0
	for _, Course in Courses do
		local Result = Test.Results[Course[1]]
		if Result then
			Good += if Result.Good then 1 else 0
			table.insert(Lines, string.format("%s %-12s %s len %.0f/%s t%.1f low%.0f away%.1f found%.2f routes%d seen%s step%.1fms", if Result.Good then "OK " else "BAD", Course[1], tostring(Result.State), Result.Length or -1, tostring(Result.Most), Result.Time or -1, Result.Lowest or -1, Result.Away or -1, Result.FoundAt or -1, Result.Routes or 0, tostring(Result.Seen), Result.StepMost or 0))
		end
	end
	Lines[#Lines + 1] = `{Good}/{Total}`
	return Lines
end
