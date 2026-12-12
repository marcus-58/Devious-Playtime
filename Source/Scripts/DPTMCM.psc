Scriptname DPTMCM extends SKI_ConfigBase

; --- Option IDs ---
Int _oidRuleMode
Int _oidTone
Int _oidStrategy
Int _oidAllowShock
Int _oidAllowHeavy
Int _oidAllowContraption
Int _oidAutoUndress
Int _oidTravelHeavy
Int _oidPreset
Int _oidAutoTheme
Int _oidOOCKey
Int _oidMenuKey
Int _oidCooldown

Int _oidSlapDaButt
Int _oidStraponFF
Int _oidSliceChance
Int _oidMasochism
Int _oidPublicShowK
Int _oidTravelN
Int _oidTravelMaxOrg
Int _oidEscapeMaxOrg
Int _oidEscapeMinVib
Int _oidSurfDur
Int _oidOverloadCnt
Int _oidContraptionDur
Int _oidPublicTravel
Int _oidDedIntMin
Int _oidDedIntMax
Int _oidTravelIntMin
Int _oidTravelIntMax
Int _oidEndurIntMin
Int _oidEndurIntMax

Int _oidStatDom
Int _oidStatMode
Int _oidStatMood
Int _oidStatMeter
Int _oidStatApplied
Int _oidStatScanner
Int _oidStatIni

Int _oidReloadJson
Int _oidOOCReset
Int _oidEndKeep
Int _oidEndStrip

String[] _ruleModes
String[] _tones
String[] _strategies
String[] _presetIds
String[] _presetLabels

DPTController Function Ctrl()
	Return (Self as Quest) as DPTController
EndFunction

Int Function GetVersion()
	Return 2
EndFunction

Event OnConfigInit()
	BuildPages()
	InitArrays()
EndEvent

Event OnVersionUpdate(Int a_version)
	BuildPages()
	InitArrays()
EndEvent

Function BuildPages()
	Pages = new String[4]
	Pages[0] = "$DPT_PageCore"
	Pages[1] = "$DPT_PagePacing"
	Pages[2] = "$DPT_PageMinigames"
	Pages[3] = "$DPT_PageStatus"
EndFunction

Event OnGameReload()
	Parent.OnGameReload()
	InitArrays()
	Ctrl().OnGameReload()
EndEvent

Function InitArrays()
	_ruleModes = new String[2]
	_ruleModes[0] = "$DPT_RuleSub"
	_ruleModes[1] = "$DPT_RuleDom"

	_tones = new String[2]
	_tones[0] = "$DPT_TonePlayful"
	_tones[1] = "$DPT_ToneStrict"

	_strategies = new String[3]
	_strategies[0] = "$DPT_StratFlirt"
	_strategies[1] = "$DPT_StratExposed"
	_strategies[2] = "$DPT_StratChastity"

	If DPTNative.IsScannerReady()
		_presetIds = DPTNative.GetPresetIds()
		_presetLabels = DPTNative.GetPresetLabels()
	Else
		_presetIds = None
		_presetLabels = None
	EndIf
	If _presetIds.Length == 0 || _presetIds.Length != _presetLabels.Length
		_presetIds = new String[9]
		_presetLabels = new String[9]
		_presetIds[0] = "none"
		_presetLabels[0] = "None (All Scanned)"
		_presetIds[1] = "ebonite_black"
		_presetLabels[1] = "Black Ebonite / Latex"
		_presetIds[2] = "ebonite_red"
		_presetLabels[2] = "Red Ebonite / Latex"
		_presetIds[3] = "ebonite_white"
		_presetLabels[3] = "White Ebonite / Latex"
		_presetIds[4] = "leather_black"
		_presetLabels[4] = "Black Leather"
		_presetIds[5] = "leather_red"
		_presetLabels[5] = "Red Leather"
		_presetIds[6] = "leather_white"
		_presetLabels[6] = "White Leather"
		_presetIds[7] = "metal_iron"
		_presetLabels[7] = "Metal & Iron"
		_presetIds[8] = "rope"
		_presetLabels[8] = "Rope"
	EndIf
EndFunction

Int Function FindPresetIndex(String asPresetId)
	Int i = 0
	While i < _presetIds.Length
		If _presetIds[i] == asPresetId
			Return i
		EndIf
		i += 1
	EndWhile
	Return 0
EndFunction

Event OnPageReset(String asPage)
	InitArrays()
	DPTController c = Ctrl()
	SetCursorFillMode(TOP_TO_BOTTOM)

	If asPage == "" || asPage == Pages[0]
		Int domLockFlag = OPTION_FLAG_NONE
		If c.RuleManagementMode == 1 && c.ContractDomRef != None
			domLockFlag = OPTION_FLAG_DISABLED
		EndIf

		SetCursorPosition(0)
		AddHeaderOption("$DPT_HdrManagement")
		_oidRuleMode = AddMenuOption("$DPT_RuleMode", _ruleModes[c.RuleManagementMode])
		_oidTone = AddMenuOption("$DPT_Tone", _tones[c.Tone])
		_oidStrategy = AddMenuOption("$DPT_Strategy", _strategies[c.Strategy], domLockFlag)
		_oidAutoUndress = AddToggleOption("$DPT_AutoUndress", c.AutoUndress, domLockFlag)
		_oidTravelHeavy = AddToggleOption("$DPT_TravelHeavy", c.TravelAllowHeavy, domLockFlag)

		AddEmptyOption()
		AddHeaderOption("$DPT_HdrHardLimits")
		_oidAllowShock = AddToggleOption("$DPT_AllowShock", c.AllowShock)
		_oidAllowHeavy = AddToggleOption("$DPT_AllowHeavy", c.AllowHeavyBondage)
		_oidAllowContraption = AddToggleOption("$DPT_AllowContraption", c.AllowContraption)

		SetCursorPosition(1)
		AddHeaderOption("$DPT_HdrGearPrefs")
		Int presetIdx = FindPresetIndex(c.ActivePresetId)
		If presetIdx == 0 && c.ActivePresetId != "none" && _presetIds.Length > 0
			c.ActivePresetId = _presetIds[0]
		EndIf
		_oidPreset = AddMenuOption("$DPT_PrefPreset", _presetLabels[presetIdx])
		_oidAutoTheme = AddToggleOption("$DPT_AutoTheme", c.AutoThemeWhenNone)

		AddEmptyOption()
		AddHeaderOption("$DPT_HdrControls")
		_oidMenuKey = AddKeyMapOption("$DPT_MenuKey", c.ActionMenuKey)
		_oidOOCKey = AddKeyMapOption("$DPT_OOCKey", c.OOCKey)
		_oidCooldown = AddSliderOption("$DPT_Cooldown", c.ActionCooldownSec, "{0} s")

	ElseIf asPage == Pages[1]
		SetCursorPosition(0)
		AddHeaderOption("$DPT_HdrPacing")
		_oidDedIntMin = AddSliderOption("$DPT_DedIntMin", c.DedicatedIntervalMin, "{0} s")
		_oidDedIntMax = AddSliderOption("$DPT_DedIntMax", c.DedicatedIntervalMax, "{0} s")
		AddEmptyOption()
		_oidTravelIntMin = AddSliderOption("$DPT_TravelIntMin", c.TravelIntervalMin, "{0} min")
		_oidTravelIntMax = AddSliderOption("$DPT_TravelIntMax", c.TravelIntervalMax, "{0} min")
		AddEmptyOption()
		_oidEndurIntMin = AddSliderOption("$DPT_EndurIntMin", c.TravelEnduranceIntervalMin, "{0} min")
		_oidEndurIntMax = AddSliderOption("$DPT_EndurIntMax", c.TravelEnduranceIntervalMax, "{0} min")

		SetCursorPosition(1)
		AddHeaderOption("$DPT_HdrPresentation")
		_oidSlapDaButt = AddToggleOption("$DPT_SlapDaButt", c.UseSlapDaButt)
		_oidStraponFF = AddToggleOption("$DPT_StraponFF", c.AllowStraponFF)
		_oidSliceChance = AddSliderOption("$DPT_SliceChance", c.Layer2SliceChance, "{0}%")
		_oidMasochism = AddSliderOption("$DPT_Masochism", c.MasochismMultiplier, "{2}x")
		_oidPublicTravel = AddToggleOption("$DPT_PublicTravel", c.TravelPublicTremor)

	ElseIf asPage == Pages[2]
		SetCursorPosition(0)
		AddHeaderOption("$DPT_HdrOutdoorTrials")
		_oidPublicShowK = AddSliderOption("$DPT_PublicShowK", c.PublicShowTargetCount, "{0}")
		_oidTravelN = AddSliderOption("$DPT_TravelN", c.TravelEnduranceTarget, "{0}")
		_oidTravelMaxOrg = AddSliderOption("$DPT_TravelMaxOrg", c.TravelEnduranceMaxOrgasms, "{0}")
		AddEmptyOption()
		AddHeaderOption("$DPT_HdrEscapeTrial")
		_oidEscapeMinVib = AddSliderOption("$DPT_EscapeMinVib", c.EscapeMinVibrators, "{0}")
		_oidEscapeMaxOrg = AddSliderOption("$DPT_EscapeMaxOrg", c.EscapeMaxOrgasms, "{0}")

		SetCursorPosition(1)
		AddHeaderOption("$DPT_HdrDedicatedTrials")
		_oidSurfDur = AddSliderOption("$DPT_SurfDur", c.EdgeSurfDuration, "{0} s")
		AddEmptyOption()
		AddHeaderOption("$DPT_HdrPunishments")
		_oidOverloadCnt = AddSliderOption("$DPT_OverloadCnt", c.OverloadTargetOrgasms, "{0}")
		_oidContraptionDur = AddSliderOption("$DPT_ContraptionDur", c.ContraptionDuration, "{0} s")

	ElseIf asPage == Pages[3]
		SetCursorPosition(0)
		AddHeaderOption("$DPT_HdrStatus")
		String domStr = "None"
		If c.ContractDomRef != None
			domStr = c.ContractDomRef.GetDisplayName()
		EndIf
		String modeStr = "Idle"
		If c.SessionMode == 1
			modeStr = "Travel Loop"
		ElseIf c.SessionMode == 2
			modeStr = "Dedicated Session"
		EndIf
		String moodStr = "Neutral"
		If c.DomMood == 0
			moodStr = "Pleased"
		ElseIf c.DomMood == 2
			moodStr = "Pressuring"
		EndIf
		_oidStatDom = AddTextOption("$DPT_StatDom", domStr, OPTION_FLAG_DISABLED)
		_oidStatMode = AddTextOption("$DPT_StatMode", modeStr, OPTION_FLAG_DISABLED)
		_oidStatMood = AddTextOption("$DPT_StatMood", moodStr, OPTION_FLAG_DISABLED)
		_oidStatMeter = AddTextOption("$DPT_StatMeter", (BSSNative.GetOrgasmMeter() as Int) + "%", OPTION_FLAG_DISABLED)
		_oidStatApplied = AddTextOption("$DPT_StatApplied", c.GetDeviceMgr().GetAppliedCount() + "", OPTION_FLAG_DISABLED)
		String scanStr = "DDX fallback (DLL inactive)"
		If DPTNative.IsScannerReady()
			Int totScan = DPTNative.GetTotalScannedCount()
			Int hitScan = DPTNative.GetPresetMatchCount(c.ActivePresetId)
			scanStr = totScan + " total (" + hitScan + " matched)"
		EndIf
		_oidStatScanner = AddTextOption("$DPT_StatScanner", scanStr, OPTION_FLAG_DISABLED)
		_oidStatIni = AddTextOption("$DPT_StatIni", IniStatus(), OPTION_FLAG_DISABLED)

		SetCursorPosition(1)
		AddHeaderOption("$DPT_HdrMaintenance")
		_oidReloadJson = AddTextOption("$DPT_ReloadAll", "$DPT_Run")
		_oidOOCReset = AddTextOption("$DPT_OOCReset", "$DPT_Run")
		_oidEndKeep = AddTextOption("$DPT_EndKeep", "$DPT_Run")
		_oidEndStrip = AddTextOption("$DPT_EndStrip", "$DPT_Run")
	EndIf
EndEvent

String Function IniStatus()
	If DPTNative.IsNativeLoaded()
		Return DPTNative.GetIniStatus()
	EndIf
	Return "Defaults (DLL inactive)"
EndFunction

Event OnOptionMenuOpen(Int aiOption)
	DPTController c = Ctrl()
	If aiOption == _oidRuleMode
		SetMenuDialogOptions(_ruleModes)
		SetMenuDialogStartIndex(c.RuleManagementMode)
		SetMenuDialogDefaultIndex(0)
	ElseIf aiOption == _oidTone
		SetMenuDialogOptions(_tones)
		SetMenuDialogStartIndex(c.Tone)
		SetMenuDialogDefaultIndex(0)
	ElseIf aiOption == _oidStrategy
		SetMenuDialogOptions(_strategies)
		SetMenuDialogStartIndex(c.Strategy)
		SetMenuDialogDefaultIndex(0)
	ElseIf aiOption == _oidPreset
		SetMenuDialogOptions(_presetLabels)
		SetMenuDialogStartIndex(FindPresetIndex(c.ActivePresetId))
		SetMenuDialogDefaultIndex(0)
	EndIf
EndEvent

Event OnOptionMenuAccept(Int aiOption, Int aiIndex)
	DPTController c = Ctrl()
	If aiOption == _oidRuleMode
		c.RuleManagementMode = aiIndex
		c.SyncGlobals()
		ForcePageReset()
	ElseIf aiOption == _oidTone
		c.Tone = aiIndex
		c.SyncGlobals()
		SetMenuOptionValue(aiOption, _tones[aiIndex])
	ElseIf aiOption == _oidStrategy
		c.Strategy = aiIndex
		c.SyncGlobals()
		SetMenuOptionValue(aiOption, _strategies[aiIndex])
	ElseIf aiOption == _oidPreset
		If aiIndex >= 0 && aiIndex < _presetIds.Length
			c.ActivePresetId = _presetIds[aiIndex]
			c.SyncLegacyMaterialColorFromPreset(c.ActivePresetId)
			SetMenuOptionValue(aiOption, _presetLabels[aiIndex])
		EndIf
	EndIf
EndEvent

Event OnOptionSliderOpen(Int aiOption)
	DPTController c = Ctrl()
	If aiOption == _oidCooldown
		SetSliderDialogStartValue(c.ActionCooldownSec)
		SetSliderDialogDefaultValue(25)
		SetSliderDialogRange(10, 100)
		SetSliderDialogInterval(5)
	ElseIf aiOption == _oidSliceChance
		SetSliderDialogStartValue(c.Layer2SliceChance)
		SetSliderDialogDefaultValue(35)
		SetSliderDialogRange(0, 100)
		SetSliderDialogInterval(5)
	ElseIf aiOption == _oidMasochism
		SetSliderDialogStartValue(c.MasochismMultiplier)
		SetSliderDialogDefaultValue(1.0)
		SetSliderDialogRange(0.5, 1.5)
		SetSliderDialogInterval(0.05)
	ElseIf aiOption == _oidPublicShowK
		SetSliderDialogStartValue(c.PublicShowTargetCount)
		SetSliderDialogDefaultValue(3)
		SetSliderDialogRange(1, 8)
		SetSliderDialogInterval(1)
	ElseIf aiOption == _oidTravelN
		SetSliderDialogStartValue(c.TravelEnduranceTarget)
		SetSliderDialogDefaultValue(5)
		SetSliderDialogRange(2, 15)
		SetSliderDialogInterval(1)
	ElseIf aiOption == _oidTravelMaxOrg
		SetSliderDialogStartValue(c.TravelEnduranceMaxOrgasms)
		SetSliderDialogDefaultValue(1)
		SetSliderDialogRange(1, 3)
		SetSliderDialogInterval(1)
	ElseIf aiOption == _oidEscapeMaxOrg
		SetSliderDialogStartValue(c.EscapeMaxOrgasms)
		SetSliderDialogDefaultValue(1)
		SetSliderDialogRange(1, 3)
		SetSliderDialogInterval(1)
	ElseIf aiOption == _oidEscapeMinVib
		SetSliderDialogStartValue(c.EscapeMinVibrators)
		SetSliderDialogDefaultValue(2)
		SetSliderDialogRange(1, 4)
		SetSliderDialogInterval(1)
	ElseIf aiOption == _oidSurfDur
		SetSliderDialogStartValue(c.EdgeSurfDuration)
		SetSliderDialogDefaultValue(60)
		SetSliderDialogRange(30, 120)
		SetSliderDialogInterval(10)
	ElseIf aiOption == _oidOverloadCnt
		SetSliderDialogStartValue(c.OverloadTargetOrgasms)
		SetSliderDialogDefaultValue(2)
		SetSliderDialogRange(2, 3)
		SetSliderDialogInterval(1)
	ElseIf aiOption == _oidContraptionDur
		SetSliderDialogStartValue(c.ContraptionDuration)
		SetSliderDialogDefaultValue(120)
		SetSliderDialogRange(60, 300)
		SetSliderDialogInterval(15)
	ElseIf aiOption == _oidDedIntMin
		SetSliderDialogStartValue(c.DedicatedIntervalMin)
		SetSliderDialogDefaultValue(20)
		SetSliderDialogRange(10, 60)
		SetSliderDialogInterval(2)
	ElseIf aiOption == _oidDedIntMax
		SetSliderDialogStartValue(c.DedicatedIntervalMax)
		SetSliderDialogDefaultValue(30)
		SetSliderDialogRange(15, 90)
		SetSliderDialogInterval(5)
	ElseIf aiOption == _oidTravelIntMin
		SetSliderDialogStartValue(c.TravelIntervalMin)
		SetSliderDialogDefaultValue(60)
		SetSliderDialogRange(10, 720)
		SetSliderDialogInterval(10)
	ElseIf aiOption == _oidTravelIntMax
		SetSliderDialogStartValue(c.TravelIntervalMax)
		SetSliderDialogDefaultValue(120)
		SetSliderDialogRange(10, 720)
		SetSliderDialogInterval(10)
	ElseIf aiOption == _oidEndurIntMin
		SetSliderDialogStartValue(c.TravelEnduranceIntervalMin)
		SetSliderDialogDefaultValue(30)
		SetSliderDialogRange(10, 720)
		SetSliderDialogInterval(10)
	ElseIf aiOption == _oidEndurIntMax
		SetSliderDialogStartValue(c.TravelEnduranceIntervalMax)
		SetSliderDialogDefaultValue(60)
		SetSliderDialogRange(10, 720)
		SetSliderDialogInterval(10)
	EndIf
EndEvent

Event OnOptionSliderAccept(Int aiOption, Float afValue)
	DPTController c = Ctrl()
	If aiOption == _oidCooldown
		c.ActionCooldownSec = afValue as Int
		SetSliderOptionValue(aiOption, c.ActionCooldownSec, "{0} s")
	ElseIf aiOption == _oidSliceChance
		c.Layer2SliceChance = afValue as Int
		SetSliderOptionValue(aiOption, c.Layer2SliceChance, "{0}%")
	ElseIf aiOption == _oidMasochism
		c.MasochismMultiplier = afValue
		SetSliderOptionValue(aiOption, c.MasochismMultiplier, "{2}x")
	ElseIf aiOption == _oidPublicShowK
		c.PublicShowTargetCount = afValue as Int
		SetSliderOptionValue(aiOption, c.PublicShowTargetCount, "{0}")
	ElseIf aiOption == _oidTravelN
		c.TravelEnduranceTarget = afValue as Int
		SetSliderOptionValue(aiOption, c.TravelEnduranceTarget, "{0}")
	ElseIf aiOption == _oidTravelMaxOrg
		c.TravelEnduranceMaxOrgasms = afValue as Int
		SetSliderOptionValue(aiOption, c.TravelEnduranceMaxOrgasms, "{0}")
	ElseIf aiOption == _oidEscapeMaxOrg
		c.EscapeMaxOrgasms = afValue as Int
		SetSliderOptionValue(aiOption, c.EscapeMaxOrgasms, "{0}")
	ElseIf aiOption == _oidEscapeMinVib
		c.EscapeMinVibrators = afValue as Int
		SetSliderOptionValue(aiOption, c.EscapeMinVibrators, "{0}")
	ElseIf aiOption == _oidSurfDur
		c.EdgeSurfDuration = afValue as Int
		SetSliderOptionValue(aiOption, c.EdgeSurfDuration, "{0} s")
	ElseIf aiOption == _oidOverloadCnt
		c.OverloadTargetOrgasms = afValue as Int
		SetSliderOptionValue(aiOption, c.OverloadTargetOrgasms, "{0}")
	ElseIf aiOption == _oidContraptionDur
		c.ContraptionDuration = afValue as Int
		SetSliderOptionValue(aiOption, c.ContraptionDuration, "{0} s")
	ElseIf aiOption == _oidDedIntMin
		c.DedicatedIntervalMin = afValue as Int
		If c.DedicatedIntervalMax < c.DedicatedIntervalMin
			c.DedicatedIntervalMax = c.DedicatedIntervalMin
			SetSliderOptionValue(_oidDedIntMax, c.DedicatedIntervalMax, "{0} s")
		EndIf
		SetSliderOptionValue(aiOption, c.DedicatedIntervalMin, "{0} s")
	ElseIf aiOption == _oidDedIntMax
		c.DedicatedIntervalMax = afValue as Int
		If c.DedicatedIntervalMin > c.DedicatedIntervalMax
			c.DedicatedIntervalMin = c.DedicatedIntervalMax
			SetSliderOptionValue(_oidDedIntMin, c.DedicatedIntervalMin, "{0} s")
		EndIf
		SetSliderOptionValue(aiOption, c.DedicatedIntervalMax, "{0} s")
	ElseIf aiOption == _oidTravelIntMin
		c.TravelIntervalMin = afValue as Int
		If c.TravelIntervalMax < c.TravelIntervalMin
			c.TravelIntervalMax = c.TravelIntervalMin
			SetSliderOptionValue(_oidTravelIntMax, c.TravelIntervalMax, "{0} min")
		EndIf
		SetSliderOptionValue(aiOption, c.TravelIntervalMin, "{0} min")
	ElseIf aiOption == _oidTravelIntMax
		c.TravelIntervalMax = afValue as Int
		If c.TravelIntervalMin > c.TravelIntervalMax
			c.TravelIntervalMin = c.TravelIntervalMax
			SetSliderOptionValue(_oidTravelIntMin, c.TravelIntervalMin, "{0} min")
		EndIf
		SetSliderOptionValue(aiOption, c.TravelIntervalMax, "{0} min")
	ElseIf aiOption == _oidEndurIntMin
		c.TravelEnduranceIntervalMin = afValue as Int
		If c.TravelEnduranceIntervalMax < c.TravelEnduranceIntervalMin
			c.TravelEnduranceIntervalMax = c.TravelEnduranceIntervalMin
			SetSliderOptionValue(_oidEndurIntMax, c.TravelEnduranceIntervalMax, "{0} min")
		EndIf
		SetSliderOptionValue(aiOption, c.TravelEnduranceIntervalMin, "{0} min")
	ElseIf aiOption == _oidEndurIntMax
		c.TravelEnduranceIntervalMax = afValue as Int
		If c.TravelEnduranceIntervalMin > c.TravelEnduranceIntervalMax
			c.TravelEnduranceIntervalMin = c.TravelEnduranceIntervalMax
			SetSliderOptionValue(_oidEndurIntMin, c.TravelEnduranceIntervalMin, "{0} min")
		EndIf
		SetSliderOptionValue(aiOption, c.TravelEnduranceIntervalMax, "{0} min")
	EndIf
EndEvent

Event OnOptionKeyMapChange(Int aiOption, Int aiKeyCode, String asConflictControl, String asConflictName)
	DPTController c = Ctrl()
	If aiOption == _oidMenuKey
		c.ActionMenuKey = aiKeyCode
		SetKeyMapOptionValue(aiOption, aiKeyCode)
		c.GetMenuMgr().RefreshHotkeys()
	ElseIf aiOption == _oidOOCKey
		c.OOCKey = aiKeyCode
		SetKeyMapOptionValue(aiOption, aiKeyCode)
		c.GetMenuMgr().RefreshHotkeys()
	EndIf
EndEvent

Event OnOptionSelect(Int aiOption)
	DPTController c = Ctrl()
	If aiOption == _oidAllowShock
		c.AllowShock = !c.AllowShock
		SetToggleOptionValue(aiOption, c.AllowShock)
	ElseIf aiOption == _oidAllowHeavy
		c.AllowHeavyBondage = !c.AllowHeavyBondage
		SetToggleOptionValue(aiOption, c.AllowHeavyBondage)
	ElseIf aiOption == _oidAllowContraption
		c.AllowContraption = !c.AllowContraption
		SetToggleOptionValue(aiOption, c.AllowContraption)
	ElseIf aiOption == _oidAutoUndress
		c.AutoUndress = !c.AutoUndress
		SetToggleOptionValue(aiOption, c.AutoUndress)
	ElseIf aiOption == _oidTravelHeavy
		c.TravelAllowHeavy = !c.TravelAllowHeavy
		SetToggleOptionValue(aiOption, c.TravelAllowHeavy)
	ElseIf aiOption == _oidSlapDaButt
		c.UseSlapDaButt = !c.UseSlapDaButt
		SetToggleOptionValue(aiOption, c.UseSlapDaButt)
	ElseIf aiOption == _oidStraponFF
		c.AllowStraponFF = !c.AllowStraponFF
		SetToggleOptionValue(aiOption, c.AllowStraponFF)
	ElseIf aiOption == _oidPublicTravel
		c.TravelPublicTremor = !c.TravelPublicTremor
		SetToggleOptionValue(aiOption, c.TravelPublicTremor)
	ElseIf aiOption == _oidAutoTheme
		c.AutoThemeWhenNone = !c.AutoThemeWhenNone
		SetToggleOptionValue(aiOption, c.AutoThemeWhenNone)
	ElseIf aiOption == _oidReloadJson
		c.GetConfig().ReloadAll()
		If DPTNative.IsNativeLoaded()
			DPTNative.ReloadIni()
			c.GetMinigameMgr().RefreshCurrentStimulation()
		EndIf
		String scanResult = "Scanner inactive (DDX fallback)."
		If DPTNative.IsScannerReady()
			Int rescanned = DPTNative.ReloadAndRescan()
			Int hitNow = DPTNative.GetPresetMatchCount(c.ActivePresetId)
			scanResult = "Scanner: " + rescanned + " total, " + hitNow + " matched."
		EndIf
		InitArrays()
		ForcePageReset()
		ShowMessage("Devious Playtime: JSON reloaded. INI: " + IniStatus() + ". " + scanResult, False)
	ElseIf aiOption == _oidOOCReset
		; Fixes R08: unified OOC reset restores punishment swaps & contraption too!
		c.ResetStuckLocksAndAnimations()
		ShowMessage("Devious Playtime: Stuck locks, swaps, and animations cleared.", False)
	ElseIf aiOption == _oidEndKeep
		c.EndSession(False, False)
		ForcePageReset()
	ElseIf aiOption == _oidEndStrip
		c.EndSession(True, False)
		ForcePageReset()
	EndIf
EndEvent

Event OnOptionHighlight(Int aiOption)
	If aiOption == _oidRuleMode
		SetInfoText("$DPT_HelpRuleMode")
	ElseIf aiOption == _oidTone
		SetInfoText("$DPT_HelpTone")
	ElseIf aiOption == _oidStrategy
		SetInfoText("$DPT_HelpStrategy")
	ElseIf aiOption == _oidAutoUndress
		SetInfoText("$DPT_HelpAutoUndress")
	ElseIf aiOption == _oidTravelHeavy
		SetInfoText("$DPT_HelpTravelHeavy")
	ElseIf aiOption == _oidAllowShock
		SetInfoText("$DPT_HelpAllowShock")
	ElseIf aiOption == _oidAllowHeavy
		SetInfoText("$DPT_HelpAllowHeavy")
	ElseIf aiOption == _oidAllowContraption
		SetInfoText("$DPT_HelpAllowContraption")
	ElseIf aiOption == _oidPreset
		SetInfoText("$DPT_HelpGearPrefs")
	ElseIf aiOption == _oidAutoTheme
		SetInfoText("$DPT_HelpAutoTheme")
	ElseIf aiOption == _oidMenuKey
		SetInfoText("$DPT_HelpMenuKey")
	ElseIf aiOption == _oidOOCKey
		SetInfoText("$DPT_HelpOOCKey")
	ElseIf aiOption == _oidCooldown
		SetInfoText("$DPT_HelpCooldown")
	ElseIf aiOption == _oidDedIntMin || aiOption == _oidDedIntMax
		SetInfoText("$DPT_HelpDedInterval")
	ElseIf aiOption == _oidTravelIntMin || aiOption == _oidTravelIntMax
		SetInfoText("$DPT_HelpTravelInterval")
	ElseIf aiOption == _oidEndurIntMin || aiOption == _oidEndurIntMax
		SetInfoText("$DPT_HelpEndurInterval")
	ElseIf aiOption == _oidSlapDaButt
		SetInfoText("$DPT_HelpSlapDaButt")
	ElseIf aiOption == _oidStraponFF
		SetInfoText("$DPT_HelpStraponFF")
	ElseIf aiOption == _oidSliceChance
		SetInfoText("$DPT_HelpSliceChance")
	ElseIf aiOption == _oidMasochism
		SetInfoText("$DPT_HelpMasochism")
	ElseIf aiOption == _oidPublicTravel
		SetInfoText("$DPT_HelpPublicTravel")
	ElseIf aiOption == _oidPublicShowK
		SetInfoText("$DPT_HelpPublicShow")
	ElseIf aiOption == _oidTravelN
		SetInfoText("$DPT_HelpTravelN")
	ElseIf aiOption == _oidTravelMaxOrg || aiOption == _oidEscapeMaxOrg
		SetInfoText("$DPT_HelpFailOrgasmLimit")
	ElseIf aiOption == _oidEscapeMinVib
		SetInfoText("$DPT_HelpEscapeMinVib")
	ElseIf aiOption == _oidSurfDur
		SetInfoText("$DPT_HelpSurfDur")
	ElseIf aiOption == _oidOverloadCnt
		SetInfoText("$DPT_HelpOverloadCnt")
	ElseIf aiOption == _oidContraptionDur
		SetInfoText("$DPT_HelpContraptionDur")
	ElseIf aiOption == _oidStatDom
		SetInfoText("$DPT_HelpStatDom")
	ElseIf aiOption == _oidStatMode
		SetInfoText("$DPT_HelpStatMode")
	ElseIf aiOption == _oidStatMood
		SetInfoText("$DPT_HelpStatMood")
	ElseIf aiOption == _oidStatMeter
		SetInfoText("$DPT_HelpStatMeter")
	ElseIf aiOption == _oidStatApplied
		SetInfoText("$DPT_HelpStatApplied")
	ElseIf aiOption == _oidStatScanner
		SetInfoText("$DPT_HelpStatScanner")
	ElseIf aiOption == _oidStatIni
		SetInfoText("$DPT_HelpStatIni")
	ElseIf aiOption == _oidReloadJson
		SetInfoText("$DPT_HelpReloadAll")
	ElseIf aiOption == _oidOOCReset
		SetInfoText("$DPT_HelpOOCReset")
	ElseIf aiOption == _oidEndKeep
		SetInfoText("$DPT_HelpEndKeep")
	ElseIf aiOption == _oidEndStrip
		SetInfoText("$DPT_HelpEndStrip")
	EndIf
EndEvent
