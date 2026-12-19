local AddonName, MKPT_env, _ = ...

local Utils = MKPT_env.Utils
local L = MKPT_env.L

local minimapIcon = LibStub("LibDBIcon-1.0")

local MKPT_LDB = LibStub("LibDataBroker-1.1"):NewDataObject("MyusKnowledgePointsTracker", {
  type = "data source",
  text = L["Knowledge Point Tracker"],
  icon = "Interface\\Icons\\INV_Misc_Book_11",
  OnClick = function(_, buttonName)
    if buttonName == "LeftButton" then
      if IsControlKeyDown() then
        MKPT_env.ToggleAutoHide()
      else
        MKPT_env.ToggleUi()
      end
    elseif buttonName == "RightButton" then
      MKPT_env.ShowRightClickMenu()
    end
  end,
  OnTooltipShow = function(tooltip)
    if not tooltip then return end

    MKPT_env.RevealUi()

    tooltip:AddLine(Utils.WhiteTextColor(L["Knowledge Point Tracker"]))
    tooltip:AddLine(CreateAtlasMarkup("newplayertutorial-icon-mouse-leftbutton") .. " - " .. BINDING_NAME_MOVIE_RECORDING_GUI)
    tooltip:AddLine(CreateAtlasMarkup("newplayertutorial-icon-mouse-rightbutton") .. " - " .. CLICK_BINDING_OPEN_MENU)
    tooltip:AddLine(Utils.WhiteTextColor("Ctrl+")..CreateAtlasMarkup("newplayertutorial-icon-mouse-leftbutton") .. " - " .. L["Auto Hide on/off"])
  end,
  OnLeave = function(displayFrame)
    MKPT_env.RefreshAutoHide()
  end
}
)

function MKPT_env.InitializeMinimapIcon()
  local db = MKPT_env.db
  minimapIcon:Register(AddonName, MKPT_LDB, db.minimap)
  local button = minimapIcon.GetMinimapButton and minimapIcon:GetMinimapButton(AddonName)
  if button and button.icon and button.CreateMaskTexture and button.icon.AddMaskTexture and not button._mkptMask then
    local mask = button:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIONAL", "CLAMPTOBLACKADDITIONAL")
    mask:SetAllPoints(button.icon)
    button.icon:AddMaskTexture(mask)
    button._mkptMask = mask
  end
  if not db.minimap.hide then
    minimapIcon:Show(AddonName)
  end
end

function MKPT_env.ToggleMinimapIcon()
  local db = MKPT_env.db
  db.minimap.hide = not db.minimap.hide

  if db.minimap.hide then
    minimapIcon:Hide(AddonName)
  else
    minimapIcon:Show(AddonName)
  end
end

function MKPT_env.InitializeCompartmentIcon()
  local db = MKPT_env.db
  if db.compartment.hide then
    minimapIcon:RemoveButtonFromCompartment(AddonName)
  else
    minimapIcon:AddButtonToCompartment(AddonName)
  end
end

function MKPT_env.ToggleCompartmentIcon()
  local db = MKPT_env.db
  db.compartment.hide = not db.compartment.hide

  if db.compartment.hide then
    minimapIcon:RemoveButtonFromCompartment(AddonName)
  else
    minimapIcon:AddButtonToCompartment(AddonName)
  end
end
