local cloneref = cloneref or function(Object)
	return Object
end
local Players = cloneref(game:GetService("Players"))
local Workspace = cloneref(game:GetService("Workspace"))

local LocalPlayer = Players.LocalPlayer
local Flat, Up, Zero = Vector3.new(1, 0, 1), Vector3.yAxis, Vector3.zero
local Body, WideBody, BodyLift = Vector3.new(1.8, 2.6, 1.8), Vector3.new(2.2, 2.6, 2.2), Vector3.yAxis * 3.5
local StepUp, SlopeUp, SteepUp, Look = 2.1, 2.5, 12.5, 4.4
local JumpCost = 8
local DropMost, DropCost, ClimbCost, EdgeCost = 150, 1, 0.5, 0.04
local Budget, WaitBudget, MostSpots, CheckAt, GiveUp = 0.005, 0.009, 60000, 4000, 1500
local Retarget, Arrive, Stray = 6, 1.2, 3
local StreamStep, StreamHeight, StreamWait = 16, 200, 3
local FloorLift, FloorDrop = 3, 12
local Turns, Leave, FirstWait = { 30, 60, 90, 120, 150 }, 14, 0.25
local BodyBox, HopBox = Vector3.new(1.8, 2.4, 0.2), Vector3.new(1.8, 4, 0.2)
local WallBox = Vector3.new(1.6, 2, 0.8)
local Ways = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local Reach, GrowAt, LegHeight, LegDrop, PastNear, PastCost = 160, 60, 40, 200, 30, 90
local Lengths, LegTurns = { 120, 70, 35 }, { 0, 30, -30, 60, -60, 90, -90, 130, -130, 180 }
local Searching = 0
local Pathfinding = {}
Pathfinding.__index = Pathfinding

function Pathfinding.new(Character, Options)
	Options = Options or {}
	local Self = setmetatable({ Character = Character, Humanoid = Character:FindFirstChildOfClass("Humanoid"), Index = 1, Side = 1 }, Pathfinding)
	Self.Root = Self.Humanoid.RootPart
	Self.World = Character:FindFirstAncestorWhichIsA("WorldRoot")
	Self.Leg = if Self.Humanoid.RigType == Enum.HumanoidRigType.R6 then Character["Left Leg"].Size.Y else 0
	Self.Walls, Self.Passed, Self.Closest, Self.Lost = {}, {}, math.huge, 0
	Self.Swept, Self.SweptAt, Self.Moved, Self.MovedAt = {}, {}, {}, {}
	Self.Agent = { Costs = table.clone(Options.Costs or {}) }
	Self.Params = RaycastParams.new()
	Self.Params.FilterDescendantsInstances = { Character, Options.Ignore }
	Self.Params.RespectCanCollide = true
	Self:Measure()
	return Self
end

function Pathfinding:Measure()
	local Humanoid = self.Humanoid
	local Gravity = math.max(Workspace.Gravity, 1)
	local Push = if Humanoid.UseJumpPower then Humanoid.JumpPower else math.sqrt(2 * Gravity * Humanoid.JumpHeight)
	self.Gravity, self.Push = Gravity, Push
	self.Peak, self.Air = Push * Push / (2 * Gravity), 2 * Push / Gravity
	self.Speed = math.clamp(Humanoid.WalkSpeed, 8, 60)
end

function Pathfinding:Clear()
	table.clear(self.Walls)
	self.Pending, self.Goal, self.Waypoints, self.End = nil, nil, nil, nil
	self.Reason, self.Loading, self.Stale, self.Turning = nil, nil, nil, nil
	self.Index = 1
	self.Growing, self.Partial, self.Aim = nil, nil, nil
	self.Hop, self.Flew, self.Waited, self.Hopped, self.Gone = nil, nil, nil, nil, nil
end

function Pathfinding:Destroy()
	self:Clear()
	self.Destroyed = true
end

function Pathfinding:GetFeet()
	local Root = self.Root
	return Root.Position - Up * (Root.Size.Y / 2 + self.Leg + self.Humanoid.HipHeight)
end

function Pathfinding:GetSurface()
	local Feet = self:GetFeet()
	if self.Humanoid:GetState() == Enum.HumanoidStateType.Swimming then
		return self:GetFloor(Feet + Up * 5) or Feet
	end
	return Feet
end

function Pathfinding:GetFloor(Position)
	local Hit = self.World:Raycast(Position + Up * FloorLift, -Up * FloorDrop, self.Params)
	return Hit and Hit.Position
end

function Pathfinding:GetFree(Feet)
	local Push = Zero
	for _, Way in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local Hit = self.World:Blockcast(CFrame.new(Feet + BodyLift), Vector3.new(0.2, 2.6, 0.2) + Vector3.new(math.abs(Way.Z), 0, math.abs(Way.X)) * 0.8, Way * 0.85, self.Params)
		if Hit and math.abs(Hit.Normal.Y) < 0.3 then
			Push -= Way * (0.85 - Hit.Distance)
		end
	end
	return if Push.Magnitude > 0 then self:GetFloor(Feet + Push) or Feet else Feet
end

function Pathfinding:GetZones()
	local Zones = {}
	for _, Modifier in Workspace:QueryDescendants("PathfindingModifier") do
		local Cost, Part = self.Agent.Costs[Modifier.Label], Modifier.Parent
		if Cost and Cost ~= 1 and Part:IsA("BasePart") then
			table.insert(Zones, { Part = Part, Place = Part.CFrame, Half = Part.Size / 2, Cost = Cost })
		end
	end
	return Zones
end

function Pathfinding:GetCost(Position, Material, Zones)
	local Cost = self.Agent.Costs[Material.Name] or 1
	for _, Zone in Zones do
		local Offset = Zone.Place:PointToObjectSpace(Position + Up * 0.5)
		if math.abs(Offset.X) <= Zone.Half.X and math.abs(Offset.Y) <= Zone.Half.Y and math.abs(Offset.Z) <= Zone.Half.Z then
			Cost = math.max(Cost, Zone.Cost)
		end
	end
	for _, Wall in self.Walls do
		local Offset = Position - Wall.Position
		if os.clock() < Wall.Until and (Offset * Flat).Magnitude < 1.2 and math.abs(Offset.Y) < 5 then
			return math.huge
		end
	end
	return Cost
end

function Pathfinding:March(From, To, Zones, Wide)
	local Line = (To - From) * Flat
	local Count = math.max(math.ceil(Line.Magnitude / 2), 1)
	local Step = Line / Count
	local Length = Step.Magnitude
	local Side = if Wide and Length > 0 then Step.Unit:Cross(Up) else nil
	local List, Last, Total, Cost = {}, From, 0, nil
	for _ = 1, Count do
		local High = Last + Step + Up * Look
		local Down = -Up * (Look + math.max(StepUp, SlopeUp * Length))
		local Hit
		for _, Shift in { 0, 0.5, -0.5 } do
			Hit = self.World:Raycast(High + Step.Unit * Shift, Down, self.Params)
			if Hit and Last.Y - Hit.Position.Y <= math.max(StepUp, Length * 0.7) then
				High += Step.Unit * Shift
				break
			end
		end
		if not Hit or Hit.Normal.Y < 0.4 then
			return
		end
		local Rise = Hit.Position.Y - Last.Y
		if math.abs(Rise) > StepUp and (Hit.Normal.Y > 0.95 or math.abs(Rise) > SlopeUp * Length) then
			return
		end
		local Worth = self:GetCost(Hit.Position, Hit.Material, Zones)
		Cost = Cost or Worth
		if Worth ~= Cost or Worth == math.huge then
			return
		end
		for _, Sign in if Side then { 1, -1 } else {} do
			local Edge = self.World:Raycast(High + Side * Sign, Down, self.Params)
			if not Edge or math.abs(Edge.Position.Y - Hit.Position.Y) > SlopeUp then
				return
			end
		end
		local Place = CFrame.new(Last + BodyLift)
		if self.World:Blockcast(Place, Body, Hit.Position - Last, self.Params) or Wide and self.World:Blockcast(Place, WideBody, Hit.Position - Last, self.Params) then
			return
		end
		Total += ((Hit.Position - Last).Magnitude + math.max(math.abs(Rise) - Length * 0.6, 0) * ClimbCost) * Worth
		Last = Hit.Position
		table.insert(List, { Position = Last, Action = "Walk" })
	end
	if math.abs(Last.Y - To.Y) <= 1.5 then
		return List, Total
	end
end

function Pathfinding:IsShut(From, Goal, Zones, Unit, Rest)
	local Overlap = OverlapParams.new()
	Overlap.FilterDescendantsInstances, Overlap.RespectCanCollide = self.Params.FilterDescendantsInstances, true
	Overlap.CollisionGroup = self.Params.CollisionGroup
	if #self.World:GetPartBoundsInRadius(Goal + Up * 3, 0.1, Overlap) > 0 then
		return true
	end
	local Spots, All = self:Search(Goal, From, Zones, Unit, Rest, 300 / Unit ^ 2)
	return not Spots and All
end

function Pathfinding:Search(From, Goal, Zones, Unit, Rest, Most)
	local World, Params = self.World, self.Params
	local Cells, Heap, Keys, Count = {}, {}, {}, 0
	local Weight, Seen, SeenBest, Best, BestAway = 1.01, 0, 0, nil, math.huge
	local Reach, Air, Lift, Gravity, Height = self.Speed, self.Air, self.Push, self.Gravity, self.Peak
	local Range = math.max(12, Reach * Air + 3)
	local Near = if self.Loose then 8 else 5
	local StartCost = self:GetCost(From, Enum.Material.Plastic, Zones)
	local Start = { X = math.round(From.X / Unit), Z = math.round(From.Z / Unit), Position = From, Slope = 1, Cost = 1, G = 0, Kind = "Walk" }
	local End = { Position = Goal, Slope = 1, Cost = 1, G = math.huge }

	local function Push(Spot)
		local Position = Spot.Position
		if not Spot.H then
			local X, Z = math.abs(Position.X - Goal.X), math.abs(Position.Z - Goal.Z)
			local Away, Climb = math.max(X, Z) + math.min(X, Z) * 0.4142, math.max(Goal.Y - Position.Y, 0)
			Spot.H = math.sqrt(Away * Away + Climb * Climb)
		end
		local Key = Spot.G + Spot.H * Weight
		Count += 1
		local At = Count
		while At > 1 do
			local Above = At // 2
			if Keys[Above] <= Key then
				break
			end
			Heap[At], Keys[At] = Heap[Above], Keys[Above]
			At = Above
		end
		Heap[At], Keys[At] = Spot, Key
	end

	local function Pop()
		local Top, Last, Key = Heap[1], Heap[Count], Keys[Count]
		Heap[Count], Keys[Count] = nil, nil
		Count -= 1
		if Count > 0 then
			local At = 1
			while At * 2 <= Count do
				local Below = At * 2
				if Below < Count and Keys[Below + 1] < Keys[Below] then
					Below += 1
				end
				if Keys[Below] >= Key then
					break
				end
				Heap[At], Keys[At] = Heap[Below], Keys[Below]
				At = Below
			end
			Heap[At], Keys[At] = Last, Key
		end
		return Top
	end

	local function GetSpot(X, Z, High)
		local Key = (X + 1048576) * 2097152 + Z + 1048576
		local List = Cells[Key]
		if not List then
			List = {}
			Cells[Key] = List
		end
		for _, Spot in List do
			if High <= Spot.Top and High >= Spot.Low then
				return not Spot.Shut and Spot or nil
			end
		end
		local Hit = World:Raycast(Vector3.new(X * Unit, High, Z * Unit), -Up * DropMost, Params)
		local Low = if Hit then Hit.Position.Y else -math.huge
		for _, Spot in List do
			if math.abs(Spot.Low - Low) < 0.05 or Spot.Low == Low then
				Spot.Top = math.max(Spot.Top, High)
				return not Spot.Shut and Spot or nil
			end
		end
		local Spot = { Low = Low, Top = High, Shut = not Hit }
		table.insert(List, Spot)
		for _, Other in List do
			if Other.Low < Low then
				Other.Top = math.min(Other.Top, Low)
			end
		end
		if Hit then
			local Cost = self:GetCost(Hit.Position, Hit.Material, Zones)
			if Cost == math.huge and StartCost == math.huge then
				Cost = 20
			end
			Spot.X, Spot.Z, Spot.Position, Spot.Slope, Spot.Cost, Spot.G = X, Z, Hit.Position, Hit.Normal.Y, Cost, math.huge
			Spot.Shut = Cost == math.huge
		end
		return not Spot.Shut and Spot or nil
	end

	local function Reached(Spot, From, G, Kind, Via)
		if G < Spot.G - 0.001 and not Spot.Done then
			Spot.G, Spot.From, Spot.Kind, Spot.Via = G, From, Kind, Via
			Push(Spot)
		end
	end

	local function Walk(A, B)
		local Line = B.Position - A.Position
		local Away, Rise = (Line * Flat).Magnitude, Line.Y
		if B.Slope < 0.39 or math.abs(Rise) > StepUp and (math.abs(Rise) > SlopeUp * Away or (if Rise > 0 then B.Slope else math.min(A.Slope, B.Slope)) > 0.95) then
			return false
		end
		if B.X and Away > 1.5 * Unit then
			local Middle = GetSpot((A.X + B.X) // 2, (A.Z + B.Z) // 2, A.Position.Y + Look)
			if Middle and Middle.Low > math.max(A.Position.Y, B.Position.Y) + StepUp or math.abs(Rise) > 1 and (not Middle or Middle.Low < math.min(A.Position.Y, B.Position.Y) - StepUp) then
				return false
			end
		end
		local G = A.G + (Line.Magnitude + math.max(math.abs(Rise) - Away * 0.6, 0) * ClimbCost) * B.Cost + (A.Edges or 0) * EdgeCost * Unit
		if G >= B.G - 0.001 then
			return true
		end
		local Hit = World:Blockcast(CFrame.new(A.Position + BodyLift), Body, Line, Params)
		if Hit then
			return false, Hit
		end
		Reached(B, A, G, "Walk")
		return true
	end

	local function Fall(A, B)
		local Line = B.Position - A.Position
		local Away = Line * Flat
		if Line.Y > -StepUp or World:Blockcast(CFrame.new(A.Position + BodyLift), Body, Away, Params) then
			return
		end
		local Hit = World:Blockcast(CFrame.new(A.Position + Away + BodyLift), Body, Up * Line.Y, Params)
		if not Hit or Hit.Normal.Y > 0.05 then
			Reached(B, A, A.G + (Away.Magnitude + math.sqrt(-Line.Y * 2 / Gravity) * 16 - Line.Y * DropCost + 2) * B.Cost, "Drop")
		end
	end

	local function Climb(A, X, Z, Hit, Steep, Kind)
		if Hit and Hit.Instance:IsA("TrussPart") then
			local Middle = Hit.Instance.ExtentsCFrame.Position
			local Top, Side = Middle.Y + Hit.Instance.ExtentsSize.Y / 2, (Middle - A.Position) * Vector3.new(math.abs(Z), 0, math.abs(X))
			if X ~= 0 and Z ~= 0 or Side.Magnitude > 0.8 then
				return
			end
			local First = if Kind then math.floor(Hit.Distance / Unit) else 0
			for Step = First + 1, First + 4 do
				local B = GetSpot(A.X + X * Step, A.Z + Z * Step, Top + 1)
				if B and math.abs(B.Low - Top) < 1 then
					Reached(B, A, A.G + Step * Unit + (Top - A.Position.Y) * 1.4, Kind or "Climb")
					return
				end
			end
		elseif Steep or A.Slope < 0.39 or Hit and Hit.Normal.Y > 0.05 and Hit.Normal.Y < 0.75 then
			for Step = 1, 2 do
				local B = GetSpot(A.X + X * Step, A.Z + Z * Step, A.Position.Y + SteepUp)
				local Line = B and B.Position - A.Position
				if B and Line.Y > 0.5 and (B.Slope < 0.39 or A.Slope < 0.39) then
					local Block = World:Raycast(A.Position + BodyLift, Line, Params)
					if not Block or Block.Normal.Y > 0.05 then
						Reached(B, A, A.G + (Line.Magnitude * (1 + ClimbCost) + (if A.Slope < 0.39 then 0 else JumpCost)) * B.Cost, "Steep")
					end
					return
				end
			end
		end
	end

	local function IsClear(From, To)
		return not World:Blockcast(CFrame.new(From), Vector3.new(1.2, 2.6, 1.2), To - From, Params)
	end

	local function Wrap(A, X, Z)
		local High, Way = A.Position + BodyLift + Up * 2, Vector3.new(X, 0, Z) * Unit
		local Side = Vector3.new(-Z, 0, X)
		for Step = 2, 8 do
			local B = GetSpot(A.X + X * Step, A.Z + Z * Step, A.Position.Y + Look)
			local Rise = B and B.Low - A.Position.Y
			if B and B.Slope > 0.5 and math.abs(Rise) <= StepUp then
				for Wide = 1, 5 do
					for _, Sign in { 1, -1 } do
						local Via = A.Position + Way * (Step / 2) + Side * (Wide * Sign)
						local Away = ((Via - A.Position) * Flat).Magnitude + ((B.Position - Via) * Flat).Magnitude
						local Corner = Via + High - A.Position
						if Away <= Reach * Air * 1.06 + 0.5 and IsClear(High, Corner) and IsClear(Corner, B.Position + High - A.Position) then
							Reached(B, A, A.G + (Away + JumpCost + Wide * 4) * B.Cost, "Jump", Via)
							return
						end
					end
				end
			end
		end
	end

	local function Jump(A, X, Z)
		if A.Slope < 0.39 then
			return
		end
		if not A.Room then
			local Roof = World:Blockcast(CFrame.new(A.Position + BodyLift), Body, Up * (Height + 0.6), Params)
			A.Room = if Roof then Roof.Distance else Height + 0.6
		end
		if A.Room < 1.5 then
			return
		end
		local High = A.Position + BodyLift + Up * A.Room
		local Way = Vector3.new(X, 0, Z) * Unit
		local Hit = World:Blockcast(CFrame.new(High), Body, Way.Unit * Range, Params)
		local Free, Landed = if Hit then Hit.Distance else Range, 0
		if Hit and Hit.Instance:IsA("TrussPart") and Hit.Distance <= Reach * Air then
			Climb(A, X, Z, Hit, false, "Jump")
		end
		for Step = 2, Free // Way.Magnitude do
			local B = GetSpot(A.X + X * Step, A.Z + Z * Step, A.Position.Y + A.Room + 0.4)
			local Rise = B and B.Low - A.Position.Y
			if B and B.Slope > 0.5 and Rise > -8 and Rise <= A.Room then
				local Away = Way.Magnitude * Step
				local Peak = math.min(A.Room, Height)
				local Time = (Lift - math.sqrt(math.max(Lift ^ 2 - 2 * Gravity * Peak, 0)) + math.sqrt(2 * Gravity * math.max(Peak - Rise + 1.6, 0))) / Gravity
				local Block = Away <= Time * Reach + 1.5 and World:Blockcast(CFrame.new(High + Way * Step), Body, Up * (Rise - A.Room), Params)
				if Block == nil or Block and Block.Normal.Y > 0.5 and Block.Position.Y < B.Low + 5 then
					local Bare = 0
					for Index = 1, 4 do
						local Side = GetSpot(B.X + Ways[Index][1], B.Z + Ways[Index][2], B.Low + Look)
						if not Side or math.abs(Side.Low - B.Low) > StepUp then
							Bare += 1
						end
					end
					Reached(B, A, A.G + (Away + JumpCost + math.max(Rise, 0) + Bare * 2) * B.Cost, "Jump")
					Landed += 1
					if Landed == 2 then
						return
					end
				end
			end
		end
	end

	local function Spread(A)
		local OddX, OddZ, Edges, Aims = A.X % 2 ~= 0, A.Z % 2 ~= 0, 0, {}
		for Index, Way in Ways do
			local X = A.X + (if Way[1] ~= 0 then Way[1] * (if OddX then 1 else 2) elseif OddX then Way[2] else 0)
			local Z = A.Z + (if Way[2] ~= 0 then Way[2] * (if OddZ then 1 else 2) elseif OddZ then Way[1] else 0)
			local B = GetSpot(X, Z, A.Position.Y + Look)
			Aims[Index] = B or false
			if not B or B.Low < A.Position.Y - 4 then
				Edges += 1
			end
		end
		A.Edges = Edges
		for Index, Way in Ways do
			local B = Aims[Index]
			local Open, Hit = false, nil
			if B then
				Open, Hit = Walk(A, B)
			end
			if not Open then
				local Close, Steep = nil, B and B.Slope < 0.39
				for Step = 1, 2 do
					Close = GetSpot(A.X + Way[1] * Step, A.Z + Way[2] * Step, A.Position.Y + Look)
					if Close and Close ~= B then
						local CloseHit
						Steep = Steep or Close.Slope < 0.39
						Open, CloseHit = Walk(A, Close)
						Hit = CloseHit or Hit
					end
					if Open or Hit then
						break
					end
				end
				if not Open then
					Climb(A, Way[1], Way[2], Hit, Steep)
					Jump(A, Way[1], Way[2])
					if Hit and Index <= 4 and (A.Edges or 0) > 0 then
						for Shift = -2, 2 do
							for Behind = 0, 2 do
								local From = GetSpot(A.X - Way[2] * Shift - Way[1] * Behind, A.Z + Way[1] * Shift - Way[2] * Behind, A.Position.Y + Look)
								if From and From.Done and (From.Edges or 0) > 0 then
									Wrap(From, Way[1], Way[2])
								end
							end
						end
					end
					if B then
						Fall(A, B)
					end
					if Close and Close ~= B then
						Fall(A, Close)
					end
				end
			end
		end
	end

	Push(Start)
	local Under = GetSpot(Start.X, Start.Z, From.Y + Look)
	if Under then
		Walk(Start, Under)
	end
	local Limit = Most or MostSpots
	while Count > 0 and Seen < Limit do
		local Spot = Pop()
		if not Spot.Done then
			Spot.Done = true
			if Spot == End then
				Best, BestAway = End, 0
				break
			end
			Seen += 1
			local Away = (Goal - Spot.Position).Magnitude
			if Away < BestAway - 0.1 then
				Best, BestAway, SeenBest = Spot, Away, Seen
			end
			if BestAway <= Near and Seen - SeenBest > GiveUp and (Spot.G + Spot.H > Best.G + Best.H + 60 or Seen - SeenBest > GiveUp * 6) then
				break
			end
			if ((Goal - Spot.Position) * Flat).Magnitude <= 3 * Unit then
				Walk(Spot, End)
			end
			Spread(Spot)
			if Seen == 10000 or Seen == 25000 then
				Weight = if Seen == 10000 then 1.5 else 3
				local Left = Heap
				Heap, Keys, Count = {}, {}, 0
				for _, Other in Left do
					if not Other.Done then
						Push(Other)
					end
				end
			end
			if Seen == CheckAt and not Most and self:IsShut(From, Goal, Zones, Unit, Rest) then
				if Unit == 1 and not self:IsShut(From, Goal, Zones, 0.5, Rest) then
					self.Seen = Seen
					return nil, true
				end
				Limit = CheckAt + 8000
			end
			if Seen % 8 == 0 and not Rest() then
				return
			end
		end
	end
	self.Seen = Seen
	if not Best or BestAway > Near then
		return nil, Seen < Limit
	end
	local List = {}
	while Best do
		table.insert(List, Best)
		Best = Best.From
	end
	for Index = 1, #List // 2 do
		List[Index], List[#List - Index + 1] = List[#List - Index + 1], List[Index]
	end
	return List
end

function Pathfinding:Smooth(Spots, Zones, Rest)
	local Points, Index = { { Position = Spots[1].Position, Action = "Walk" } }, 1
	while Index < #Spots do
		local Last = Index
		while Last < #Spots and Spots[Last + 1].Kind == "Walk" do
			Last += 1
		end
		local From, Good, Way = Spots[Index], Index + 1, nil
		local function Try(At, Wide)
			local List, Length = self:March(From.Position, Spots[At].Position, Zones, Wide)
			if List and Length <= Spots[At].G - From.G + 0.3 then
				Good, Way = At, List
				return true
			end
			return false
		end
		if Last > Index + 1 then
			local Low, High, Step = Index + 1, Last, 2
			while Low < Last do
				local At = math.min(Index + Step, Last)
				if not Try(At, true) then
					High = At - 1
					break
				end
				Low, Step = At, Step * 2
			end
			while Low < High do
				local At = (Low + High + 1) // 2
				if Try(At, true) then
					Low = At
				else
					High = At - 1
				end
			end
			for At = math.min(Index + 4, Last), Index + 2, -1 do
				if Way or Try(At, false) then
					break
				end
			end
		end
		if Way then
			table.move(Way, 1, #Way, #Points + 1, Points)
		else
			table.insert(Points, { Position = Spots[Good].Position, Action = Spots[Good].Kind, Via = Spots[Good].Via })
		end
		Index = Good
		if not Rest() then
			return
		end
	end
	return Points
end

function Pathfinding:Compute(From, Goal, Job, Key)
	self:Measure()
	Key = Key or "Pending"
	local Zones, Began = self:GetZones(), os.clock()
	self.Zones = Zones
	local function Rest()
		if os.clock() - Began > (if self.Waypoints then Budget else WaitBudget) / Searching then
			task.wait()
			Began = os.clock()
		end
		return not Job or self[Key] == Job
	end
	Searching += 1
	local Ok, Points = pcall(function()
		From = self:GetFree(From)
		local Straight, Length = self:March(From, Goal, Zones, true)
		if Straight and Length <= (Goal - From).Magnitude * 1.05 + 0.5 then
			table.insert(Straight, 1, { Position = From, Action = "Walk" })
			return Straight
		end
		local Spots, Small = self:Search(From, Goal, Zones, 1, Rest)
		if not Spots and Small and self.Seen < 15000 and (not Job or self[Key] == Job) then
			Spots = self:Search(From, Goal, Zones, 0.5, Rest)
		end
		return Spots and self:Smooth(Spots, Zones, Rest)
	end)
	Searching -= 1
	if not Ok then
		return nil, Points
	elseif not Points then
		return nil, "NoPath"
	end
	return Points, { Destroy = function() end }
end

function Pathfinding:Use(Points, Goal, Partial)
	self.Waypoints, self.Index, self.End = Points, math.min(2, #Points), Goal
	self.Stale, self.Pending, self.Best = nil, nil, nil
	self.Partial, self.Growing, self.Fails, self.GrownAt = Partial, nil, 0, 0
	self.LookedAt = os.clock()
	local Feet = self:GetFree(self:GetSurface())
	local Far = 1
	while Far < math.min(#Points, 12) and Points[Far + 1].Action == "Walk" do
		Far += 1
	end
	for Index = Far, 2, -1 do
		local List = self:March(Feet, Points[Index].Position, self.Zones, Index > 2)
		if List then
			table.insert(List, 1, { Position = Feet, Action = "Walk" })
			self.Waypoints = table.move(Points, Index + 1, #Points, #List + 1, List)
			break
		end
	end
end

function Pathfinding:GetLeg(From, Goal, Job, Key)
	local Offset = (Goal - From) * Flat
	local Best, BestScore
	for _, Length in Lengths do
		for _, Turn in LegTurns do
			if self[Key] ~= Job then
				return
			end
			local Spot = From + CFrame.Angles(0, math.rad(Turn), 0) * Offset.Unit * math.min(Length, Offset.Magnitude)
			local Hit = self.World:Raycast(Vector3.new(Spot.X, From.Y + LegHeight, Spot.Z), -Up * LegDrop, self.Params)
			if Hit then
				local Score = ((Goal - Hit.Position) * Flat).Magnitude
				for _, Past in self.Passed do
					if ((Past - Hit.Position) * Flat).Magnitude < PastNear then
						Score += PastCost
					end
				end
				if not BestScore or Score < BestScore then
					local Points = self:Compute(From, Hit.Position, Job, Key)
					if Points and ((Points[#Points].Position - From) * Flat).Magnitude > 6 then
						Best, BestScore = Points, Score
					end
				end
			end
		end
		if Best and BestScore < Offset.Magnitude - 15 then
			break
		end
	end
	if not Best or self[Key] ~= Job then
		return
	end
	local Left = ((Goal - Best[#Best].Position) * Flat).Magnitude
	if Left < self.Closest - 10 then
		self.Closest, self.Lost = Left, 0
	else
		self.Lost += 1
	end
	if self.Lost > 12 then
		return
	end
	table.insert(self.Passed, From)
	return Best
end

function Pathfinding:Grow(Goal)
	local Job, Points = {}, self.Waypoints
	self.Growing, self.GrownAt = Job, os.clock()
	task.spawn(function()
		local From = Points[#Points].Position
		local Floor = self:GetFloor(Goal)
		local Leg, Partial = nil, false
		if Floor then
			Leg = self:Compute(From, Floor, Job, "Growing")
		end
		if not Leg and self.Growing == Job then
			Leg, Partial = self:GetLeg(From, Goal, Job, "Growing"), true
		end
		if not Leg and Workspace.StreamingEnabled and self.Growing == Job then
			local Offset = (Goal - From) * Flat
			self:Stream(From, From + Offset.Unit * math.min(Lengths[1], Offset.Magnitude), Job, "Growing")
		end
		if self.Growing ~= Job then
			return
		end
		self.Growing = nil
		if Leg then
			table.move(Leg, 2, #Leg, #Points + 1, Points)
			self.Partial, self.Fails = Partial, 0
		else
			self.Fails += 1
		end
	end)
end

function Pathfinding:IsNearEnd(Feet)
	local Last, Away = Feet, 0
	for Index = self.Index, #self.Waypoints do
		Away += (self.Waypoints[Index].Position - Last).Magnitude
		Last = self.Waypoints[Index].Position
		if Away > GrowAt then
			return false
		end
	end
	return true
end

function Pathfinding:Request(Goal)
	local Job = {}
	self.Pending, self.Goal, self.AskedAt, self.Growing = Job, Goal, os.clock(), nil
	if not self.Aim or (Goal - self.Aim).Magnitude > Retarget then
		self.Aim, self.Closest, self.Lost = Goal, math.huge, 0
		table.clear(self.Passed)
	end
	for Index = #self.Walls, 1, -1 do
		if os.clock() > self.Walls[Index].Until then
			table.remove(self.Walls, Index)
		end
	end
	task.spawn(function()
		local Loaded = false
		while self.Pending == Job do
			local Floor = self:GetFloor(Goal)
			local From = self:GetSurface()
			local Points, Reason, Partial = nil, "NoFloor", false
			if Floor then
				Points, Reason = self:Compute(From, Floor, Job)
			end
			if not Points and self.Pending == Job and (#self.Passed > 0 or ((Goal - From) * Flat).Magnitude > Reach) then
				Points, Partial = self:GetLeg(From, Goal, Job, "Pending"), true
			end
			if self.Pending ~= Job then
				return
			elseif Points then
				self:Use(Points, Goal, Partial)
				return
			end
			self.Loading = true
			local Missing = not Loaded and Workspace.StreamingEnabled and self:Stream(self:GetFeet(), Goal, Job)
			if self.Pending ~= Job then
				return
			end
			self.Loading, Loaded = nil, true
			if not Missing then
				self.Reason, self.Pending = Reason, nil
			end
		end
	end)
end

function Pathfinding:Stream(From, Goal, Job, Key)
	if not LocalPlayer then
		return false
	end
	Key = Key or "Pending"
	local Offset = (Goal - From) * Flat
	local Distance, Until = Offset.Magnitude, os.clock() + StreamWait
	local Missing, Left, Last = {}, 0, nil
	for Step = 0, Distance + StreamStep, StreamStep do
		local Point = if Distance > 0 then From + Offset.Unit * math.min(Step, Distance) else Goal
		if not self:HasGround(Point) then
			table.insert(Missing, Point)
			if not Last or (Point - Last).Magnitude >= StreamStep * 4 or Step >= Distance then
				Last = Point
				Left += 1
				task.spawn(function()
					pcall(LocalPlayer.RequestStreamAroundAsync, LocalPlayer, Point, StreamWait)
					Left -= 1
				end)
			end
		end
	end
	while #Missing > 0 and Left > 0 and os.clock() < Until and self[Key] == Job do
		task.wait()
		for Index = #Missing, 1, -1 do
			if self:HasGround(Missing[Index]) then
				table.remove(Missing, Index)
			end
		end
	end
	return Last ~= nil
end

function Pathfinding:HasGround(Point)
	return self.World:Raycast(Point + Up * StreamHeight, -Up * StreamHeight * 2, self.Params) ~= nil
end

function Pathfinding:GetHit(From, To, Height, Most)
	local Line = To - From
	if (Line * Flat).Magnitude <= 0.05 then
		return
	end
	local Direction = (Line * Flat).Unit
	local Start = From + Up * (Height or 3) - Direction
	local Hit = self.World:Blockcast(CFrame.lookAt(Start, Start + Direction), WallBox, Line + Direction, self.Params)
	if Hit and Hit.Normal:Dot(Direction) < (Most or -0.5) and math.abs(Hit.Normal.Y) < 0.5 then
		return Hit.Position, Direction
	end
end

function Pathfinding:GetOpen(Way, Length, From)
	local Last, Open = From or self:GetFeet(), 0
	while Open < Length do
		local Step = math.min(2, Length - Open)
		local Floor = self.World:Raycast(Last + Way * Step + Up * 3.5, -Up * 10.5, self.Params)
		if not Floor or Floor.Position.Y - Last.Y > 2.5 then
			break
		end
		local Start = Last + Up * 3.2
		local Hit = self.World:Blockcast(CFrame.lookAt(Start, Start + Way), BodyBox, Floor.Position - Last, self.Params)
		local Into = Hit and Hit.Normal.Y < 0.5 and (Hit.Normal * Flat):Dot(Way)
		if Into and Into < -0.35 then
			break
		end
		Last, Open = Floor.Position, Open + Step
		if Into and Into < 0 then
			Last += (Hit.Normal * Flat).Unit * (0.05 - Into * Step)
		end
	end
	return Open, Last
end

function Pathfinding:CanHop(Way)
	local Feet = self:GetFeet()
	local HopHeight = math.max(self.Peak - 1, 0)
	local Start = Feet + Up * (HopHeight + 2.2)
	if self.Humanoid.FloorMaterial == Enum.Material.Air or self.World:Raycast(Feet + Up * 3, Up * (HopHeight + 1.5), self.Params) then
		return false
	elseif self.World:Blockcast(CFrame.lookAt(Start, Start + Way), HopBox, Way * 4.5, self.Params) then
		return false
	end
	local Floor = self.World:Raycast(Feet + Way * 4.5 + Up * HopHeight, -Up * (HopHeight + 2), self.Params)
	return Floor ~= nil and Floor.Position.Y - Feet.Y > 1 and Floor.Normal.Y > 0.5
end

function Pathfinding:GoAround(Way, Length, Far)
	local Now, Turning = os.clock(), self.Turning
	if Turning and (Now - Turning.SeenAt > 0.5 or Turning.Way:Dot(Way) < 0) then
		Turning, self.Turning = nil, nil
	end
	local Straight = if Turning then math.clamp(Far or Length, Length, Leave) else Length
	local Open = self:GetOpen(Way, Straight)
	if Open >= Straight * 0.9 then
		self.Turning = nil
		return Way, false
	elseif Open <= 3 and self:CanHop(Way) then
		return Way, true
	end
	if Turning then
		Turning.SeenAt = Now
		if Now < Turning.Until and self:GetOpen(Turning.Heading, 3) >= 2.7 then
			return Turning.Heading, false
		end
	end
	local Best, BestOpen, BestSide = if Open > 1.5 then Way else Zero, math.max(Open, 1.5), self.Side
	local function Try(Side, First, Last)
		for Index = First, Last do
			local Turned = CFrame.Angles(0, math.rad(Turns[Index] * Side), 0) * Way
			local Free = self:GetOpen(Turned, Length)
			if Free > BestOpen then
				Best, BestOpen, BestSide = Turned, Free, Side
			end
			if Free >= Length * 0.9 then
				return Index
			end
		end
	end
	if Turning then
		if not Try(self.Side, 1, 4) and not Try(-self.Side, 1, 4) and not Try(self.Side, 5, 5) then
			Try(-self.Side, 5, 5)
		end
	else
		for Index = 1, 5 do
			if Try(self.Side, Index, Index) or Try(-self.Side, Index, Index) then
				break
			end
		end
	end
	self.Side = BestSide
	if Best.Magnitude > 0 then
		self.Turning = { Way = if Turning then Turning.Way else Way, Heading = Best, SeenAt = Now, Until = Now + 0.25 }
	end
	return Best, false
end

function Pathfinding:Steer(Goal)
	local Offset = (Goal - self.Root.Position) * Flat
	if Offset.Magnitude <= 1 then
		return Zero, false
	end
	if Offset.Magnitude <= 3 then
		return if self:GetOpen(Offset.Unit, Offset.Magnitude) >= Offset.Magnitude * 0.9 then Offset.Unit else Zero, false
	end
	return self:GoAround(Offset.Unit, math.min(6, Offset.Magnitude), Offset.Magnitude)
end

function Pathfinding:AddWide(Position, Direction)
	table.insert(self.Walls, { Position = Position + Direction * 0.5, Until = os.clock() + 8 })
end

function Pathfinding:GetSpot(Index, Feet)
	local Points = self.Waypoints
	local From, To = Points[math.max(Index - 1, 1)].Position, Points[Index].Position
	local Line = (To - From) * Flat
	return From:Lerp(To, math.clamp((Feet - From):Dot(Line) / math.max(Line:Dot(Line), 0.001), 0, 1))
end

function Pathfinding:HasPassed(Index, Feet, Grounded)
	local Points = self.Waypoints
	local Point = Points[Index]
	local Line = (Point.Position - Points[math.max(Index - 1, 1)].Position) * Flat
	local Left = (Point.Position - Feet) * Flat
	local Past = Line.Magnitude < 0.01 or Left:Dot(Line.Unit) < 0.4
	if Point.Action == "Walk" or Point.Action == "Steep" then
		return Past
	end
	return Past, Grounded and math.abs(Point.Position.Y - Feet.Y) < 2.5
end

function Pathfinding:IsOff(Feet)
	local Point, Spot = self.Waypoints[self.Index], self:GetSpot(self.Index, Feet)
	if ((Feet - Spot) * Flat).Magnitude > Stray then
		return true
	elseif Point.Action == "Walk" then
		return math.abs(Feet.Y - Spot.Y) > Stray
	end
	local Before = self.Waypoints[self.Index - 1].Position.Y
	return Feet.Y < math.min(Before, Point.Position.Y) - Stray or Feet.Y > math.max(Before, Point.Position.Y) + Stray
end

function Pathfinding:IsBlocked(Feet)
	local Points, Last, Away = self.Waypoints, self:GetSpot(self.Index, Feet), 0
	for Index = self.Index, #Points do
		local Point = Points[Index]
		local Line = Point.Position - Last
		if Point.Action == "Walk" and Line.Magnitude > 0.05 then
			if not self:GetFloor(Point.Position) or self.World:Blockcast(CFrame.new(Last + BodyLift), Vector3.new(1.5, 2.2, 1.5), Line, self.Params) then
				return true
			end
		end
		Last, Away = Point.Position, Away + Line.Magnitude
		if Away > 30 then
			break
		end
	end
	return false
end

function Pathfinding:IsStuck(Feet)
	local Now, Point = os.clock(), self.Waypoints[self.Index]
	local Best, Left = self.Best, ((Point.Position - Feet) * Flat).Magnitude - Feet.Y * (if Point.Action == "Climb" then 1 else 0)
	if not Best or Best.Index ~= self.Index or Left < Best.Left - 0.5 or self.Humanoid.WalkSpeed < 4 or Now - Best.SeenAt > 0.3 then
		self.Best = { Index = self.Index, Left = Left, At = Now, SeenAt = Now }
		return false
	end
	Best.SeenAt = Now
	return Now - Best.At > (if Point.Action == "Walk" then 0.8 else 2)
end

function Pathfinding:CanDash(Direction, Distance)
	if not self.Waypoints or self.Reason or self.Stale or Distance <= 0 or Direction.Magnitude < 0.01 or self.Humanoid.FloorMaterial == Enum.Material.Air then
		return false
	end
	local Feet = self:GetFeet()
	for Index = self.Index, #self.Waypoints do
		local Point = self.Waypoints[Index]
		local Offset = Point.Position - Feet
		local Along = (Offset * Flat):Dot(Direction)
		if Along <= 0 or Point.Action ~= "Walk" or math.abs(Offset.Y) > 1 or (Offset * Flat - Direction * Along).Magnitude > 1.5 then
			return false
		end
		if Along >= Distance then
			return true
		end
	end
	return false
end

function Pathfinding:CanLeap(Feet, Target, Land)
	local Line = (Target - Feet) * Flat
	if Line.Magnitude < 2 and math.abs(Target.Y - Feet.Y) <= 1.5 then
		return false
	end
	local Wall = self.World:Raycast(Feet + Up, Line, self.Params)
	if Line.Magnitude < 0.6 or Wall and not Wall.Instance:IsA("TrussPart") then
		return true
	end
	if not self.World:Raycast((Land or Target) + Up, -Up * 3, self.Params) then
		self.Best = nil
		return false
	end
	for Along = 0.1, Line.Magnitude, 0.5 do
		local Hit = self.World:Raycast(Feet + Line.Unit * Along + Up * 1.5, -Up * 3.5, self.Params)
		if not Hit or self:GetCost(Hit.Position, Hit.Material, self.Zones) == math.huge then
			return Along <= 0.6
		end
	end
	return true
end

function Pathfinding:Ride(Goal)
	local Feet, Now = self:GetFeet(), os.clock()
	if self.Humanoid.FloorMaterial == Enum.Material.Air then
		if self.Hop then
			self.Flew = true
			return "Moving", self:GetDrift(Feet, self.Hop), false
		end
		return "Moving", Zero, false
	end
	if self.Flew then
		self.Hop, self.Flew, self.Waited, self.Hopped = nil, nil, nil, true
	end
	local Offset = (Goal - Feet) * Flat
	if Offset.Magnitude < 1 then
		return
	end
	local Way, Edge, Landing, Top = Offset.Unit, nil, nil, nil
	for Along = 0.1, 14, 0.5 do
		local Hit = self.World:Raycast(Feet + Way * Along + Up * 6, -Up * 10, self.Params)
		if not Hit then
			Edge = Edge or Along
		elseif Edge then
			Landing, Top = Hit.Position, Hit.Instance
			break
		end
	end
	self.Waited = self.Waited or Now
	if Now - self.Waited > 10 then
		return
	elseif not Edge then
		if self.Hopped then
			self:Clear()
			return "Searching", Zero, false
		end
		return
	end
	local Under = self.World:Raycast(Feet + Up, -Up * 3, self.Params)
	local Drift = if Under then self:GetMotion(Under.Instance) else Zero
	local Carried = Drift.Magnitude > 0.5
	local Keep = if Carried and Under.Instance.AssemblyLinearVelocity.Magnitude < 0.5 then Drift / self.Speed else Zero
	if Landing and ((Landing - Feet) * Flat).Magnitude <= self.Speed * self.Air + 1.3 then
		local Fresh = if self.Gone and self.Gone >= self.Waited then Now - self.Gone < 0.6 else self.Hopped or Now - self.Waited > 4
		if Edge > 0.6 then
			return "Moving", Way + Keep, false
		elseif Fresh and self:GetMotion(Top):Dot(Way) <= 0.5 then
			self.Hop = Landing + Way * 1.2
			return "Moving", Way, true
		end
		return "Moving", Keep, false
	end
	self.Gone = Now
	return "Moving", if Edge > 1.2 and not Carried then Way else Keep, false
end

function Pathfinding:GetMotion(Part)
	local Now, Last, At = os.clock(), self.Moved[Part], self.MovedAt[Part]
	if Part.AssemblyLinearVelocity.Magnitude > 0.5 then
		return Part.AssemblyLinearVelocity
	elseif not Last or Now - At > 0.5 then
		self.Moved[Part], self.MovedAt[Part] = Part.Position, Now
		return Zero
	end
	local Motion = (Part.Position - Last) / math.max(Now - At, 0.001)
	if Now - At > 0.1 then
		self.Moved[Part], self.MovedAt[Part] = Part.Position, Now
	end
	return Motion
end

function Pathfinding:GetCarry(Feet, Index)
	local Points = self.Waypoints
	local Point, Next = Points[Index], Points[Index + 1]
	local Line = (Point.Position - Points[math.max(Index - 1, 1)].Position) * Flat
	local Ahead = Next and (Next.Position - Point.Position) * Flat
	if not Ahead or Line.Magnitude < 0.05 or Ahead.Magnitude < 0.05 or Ahead.Unit:Dot(Line.Unit) < 0.7 then
		return
	end
	local Speed = self.Root.AssemblyLinearVelocity.Y
	local Square = Speed * Speed + 2 * self.Gravity * (Feet.Y - Point.Position.Y)
	if Square <= 0 then
		return
	end
	local Far = Feet + Line.Unit * self.Humanoid.WalkSpeed * (Speed + math.sqrt(Square)) / self.Gravity
	local Hit = self.World:Raycast(Vector3.new(Far.X, Point.Position.Y + FloorLift, Far.Z), -Up * FloorDrop, self.Params)
	if Hit and math.abs(Hit.Position.Y - Point.Position.Y) < 1.5 and self:GetCost(Hit.Position, Hit.Material, self.Zones or {}) < math.huge then
		return Line.Unit
	end
end

function Pathfinding:GetDrift(Feet, Target)
	local Line = (Target - Feet) * Flat
	if Line.Magnitude < 0.05 then
		return Zero
	end
	local Speed = self.Root.AssemblyLinearVelocity.Y
	local Square = Speed * Speed + 2 * self.Gravity * (Feet.Y - Target.Y)
	local Time = if Square > 0 then (Speed + math.sqrt(Square)) / self.Gravity else 0
	if self.World:Raycast(self.Root.Position, Up * self.Peak, self.Params) then
		return Line.Unit
	end
	return Line.Unit * if Time > 0 then math.min(Line.Magnitude / (self.Humanoid.WalkSpeed * Time), 1) else 1
end

function Pathfinding:Dodge(Feet, Heading)
	local Now, List = os.clock(), {}
	for _, Zone in self.Zones or {} do
		local Part = Zone.Part
		if Zone.Cost == math.huge and Part.Parent then
			local Past, At = self.Swept[Part], self.SweptAt[Part]
			self.Swept[Part], self.SweptAt[Part] = Part.CFrame, Now
			if Past and Now > At and Past ~= Part.CFrame then
				table.insert(List, { Past = Past, Place = Part.CFrame, Step = Now - At, Half = Zone.Half })
			end
		end
	end
	if #List == 0 then
		return Heading, false
	end
	local function IsSafe(Way, Last, Lift)
		for Time = 0.04, Last, 0.04 do
			local Spot = Feet + Way * self.Speed * Time + Up * (1 + math.max(Lift * Time - self.Gravity * Time * Time / 2, 0))
			for _, Sweeper in List do
				local Offset = Sweeper.Past:Lerp(Sweeper.Place, 1 + Time / Sweeper.Step):PointToObjectSpace(Spot)
				if math.abs(Offset.X) <= Sweeper.Half.X + 1.2 and math.abs(Offset.Y) <= Sweeper.Half.Y + 1.2 and math.abs(Offset.Z) <= Sweeper.Half.Z + 1.2 then
					return false
				end
			end
		end
		return true
	end
	if IsSafe(Heading, 0.35, 0) then
		return Heading, false
	elseif IsSafe(Heading, self.Air + 0.15, self.Push) then
		return Heading, true
	elseif IsSafe(Zero, 0.35, 0) then
		self.Best = nil
		return Zero, false
	end
	return Heading, true
end

function Pathfinding:Start(Goal)
	local Offset = (Goal - self.Root.Position) * Flat
	local Length = math.min(Leave, Offset.Magnitude)
	if Length > 1 and self.AskedAt and os.clock() - self.AskedAt < FirstWait and self:GetOpen(Offset.Unit, Length) >= Length * 0.9 then
		return Offset.Unit, false
	end
	return Zero, false
end

function Pathfinding:Step(Goal)
	local Humanoid = self.Humanoid
	if self.Destroyed or Humanoid.Health <= 0 then
		return "Stopped", Zero, false
	end
	local Group = self.Root.CollisionGroup
	if self.Params.CollisionGroup ~= Group then
		self.Params.CollisionGroup = Group
	end
	if self.Reason and (Goal - self.Goal).Magnitude > Retarget then
		self:Clear()
	end
	if self.Reason then
		self:Measure()
		local State, Heading, Jump = self:Ride(Goal)
		if State then
			return State, Heading, Jump
		end
		return "NoPath", Zero, false
	end
	self:Measure()
	local State = Humanoid:GetState()
	local Feet, Swimming = self:GetSurface(), State == Enum.HumanoidStateType.Swimming
	local Grounded = Swimming or Humanoid.FloorMaterial ~= Enum.Material.Air and State ~= Enum.HumanoidStateType.Jumping and State ~= Enum.HumanoidStateType.Freefall
	local Points, Over = self.Waypoints, false
	while Points and self.Index <= #Points do
		local Past, Landed = self:HasPassed(self.Index, Feet, Grounded)
		if not Past or Landed == false then
			Over = Past
			break
		end
		self.Index += 1
	end
	local Next = Points and Points[self.Index + 1]
	if Grounded and Next and Next.Action == "Jump" and Points[self.Index].Action == "Walk" and ((Points[self.Index].Position - Feet) * Flat).Magnitude < Humanoid.WalkSpeed * 0.1 then
		self.Index += 1
	end
	local Walking = Points and self.Index <= #Points
	local Stuck = Walking and self:IsStuck(Feet)
	if Walking and Grounded and not self.Pending then
		if Stuck then
			local Line = (Points[self.Index].Position - Feet) * Flat
			self:AddWide(Feet + (if Line.Magnitude > 1.5 then Line.Unit * 1.5 else Line), Zero)
			self.Stale, self.Best = true, nil
		elseif self:IsOff(Feet) then
			self.Stale = true
		elseif os.clock() - (self.LookedAt or 0) > 0.15 then
			self.LookedAt = os.clock()
			self.Stale = self.Stale or self:IsBlocked(Feet)
		end
	end
	if self.Partial and Points and not self.Pending and not self.Growing and os.clock() - self.GrownAt > 1 and self:IsNearEnd(Feet) then
		self:Grow(Goal)
	end
	local Moved = self.Goal and (Goal - (if Points and not Walking then self.End else self.Goal)).Magnitude > (if Walking then math.max(Retarget, (Goal - Feet).Magnitude * 0.1) elseif Points then Arrive else Retarget)
	if Grounded and not self.Pending and (self.Stale or Moved or not self.Goal) then
		self:Request(Goal)
	end
	if not Points then
		return if self.Loading then "Loading" else "Searching", self:Start(Goal)
	elseif not Walking then
		if self.Partial and not Moved then
			if self.Fails >= 3 and not self.Growing then
				self.Reason = "NoPath"
				return "NoPath", Zero, false
			end
		elseif not self.Pending and not Moved then
			return "End", Zero, false
		end
		return "Searching", self:Start(Goal)
	end
	local Point = Points[self.Index]
	if Point.Via and ((Point.Via - Feet) * Flat):Dot(((Point.Via - Points[self.Index - 1].Position) * Flat).Unit) <= 1.8 then
		Point.Via = nil
	end
	if Point.Action == "Jump" and not Grounded then
		return "Moving", if Point.Via then ((Point.Via - Feet) * Flat).Unit else self:GetCarry(Feet, self.Index) or self:GetDrift(Feet, Point.Position), false
	end
	if Over and not Grounded then
		return "Moving", Zero, false
	end
	local Spot = self:GetSpot(self.Index, Feet)
	local Left = (Point.Position - Spot) * Flat
	local Aim = if Left.Magnitude > 2 and Point.Action ~= "Jump" then Spot + Left.Unit * 2 else Point.Via or Point.Position
	local Toward = (Aim - Feet) * Flat
	local Leap = Point.Action == "Steep" or Point.Action == "Jump" or Swimming and Point.Position.Y > Feet.Y + 0.5
	if Swimming and Leap then
		Humanoid.Jump = true
	end
	if Leap and Point.Action == "Jump" then
		Leap = self:CanLeap(Feet, Point.Via or Point.Position, Point.Position)
	end
	local Heading = if Toward.Magnitude > 0.01 then Toward.Unit else Zero
	if Grounded and not Leap then
		Heading, Leap = self:Dodge(Feet, Heading)
	end
	return "Moving", Heading, Grounded and Leap
end

return Pathfinding
