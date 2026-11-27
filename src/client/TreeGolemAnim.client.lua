--!strict
-- Mixamo root-motion на TreeGolem: Bone.Transform не реплицируется.
-- Сервер гасит у себя, клиент должен гасить у себя — иначе меш «уходит» вперёд
-- по анимации и на цикле/стопе телепортируется назад к HRP.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MODEL_NAME = "TreeGolem"
local HIP_NAMES = { "mixamorig:Hips", "Hips", "Root", "root", "Pelvis" }

local tracked: { [Model]: Bone } = {}

local function findHips(model: Model): Bone?
	for _, name in ipairs(HIP_NAMES) do
		local b = model:FindFirstChild(name, true)
		if b and b:IsA("Bone") then
			return b
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Bone") then
			local lower = string.lower(d.Name)
			if string.find(lower, "hip", 1, true) or string.find(lower, "pelvis", 1, true) then
				return d
			end
		end
	end
	return nil
end

local function cancelRootMotion(bone: Bone)
	local t = bone.Transform
	local pos = t.Position
	if math.abs(pos.X) < 1e-5 and math.abs(pos.Y) < 1e-5 and math.abs(pos.Z) < 1e-5 then
		return
	end
	local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = t:GetComponents()
	bone.Transform = CFrame.new(0, 0, 0, r00, r01, r02, r10, r11, r12, r20, r21, r22)
end

local function track(model: Model)
	if tracked[model] then
		return
	end
	local hips = findHips(model)
	if not hips then
		warn("TreeGolemAnim: Hips не найден у", model:GetFullName())
		return
	end
	tracked[model] = hips
	model.Destroying:Connect(function()
		tracked[model] = nil
	end)
end

local function scan(container: Instance)
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("Model") and child.Name == MODEL_NAME then
			track(child)
		end
	end
end

scan(Workspace)
Workspace.ChildAdded:Connect(function(child)
	if child:IsA("Model") and child.Name == MODEL_NAME then
		track(child)
	end
end)

-- После применения анимации, до физики.
RunService.PreSimulation:Connect(function()
	for model, hips in pairs(tracked) do
		if model.Parent == nil or hips.Parent == nil then
			tracked[model] = nil
		elseif model:GetAttribute("IsDead") ~= true then
			cancelRootMotion(hips)
		end
	end
end)

RunService.PostSimulation:Connect(function()
	for model, hips in pairs(tracked) do
		if model.Parent ~= nil and hips.Parent ~= nil and model:GetAttribute("IsDead") ~= true then
			cancelRootMotion(hips)
		end
	end
end)
