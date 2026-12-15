Scriptname DPTController extends Quest

; --- ESP-bound Properties ---
Actor Property PlayerRef Auto
Spell Property BreathlessSpell Auto
Spell Property FlushedZoneSpell Auto
Spell Property PublicTremorSpell Auto
Faction Property ContractDomFaction Auto
GlobalVariable Property PublicShowGlobal Auto
GlobalVariable Property ContractActiveGlobal Auto
GlobalVariable Property SessionModeGlobal Auto
GlobalVariable Property MinigameActiveGlobal Auto
GlobalVariable Property ToneGlobal Auto
GlobalVariable Property StrategyGlobal Auto
GlobalVariable Property RuleModeGlobal Auto
GlobalVariable Property SafewordGlobal Auto
GlobalVariable Property TitleCustomGlobal Auto
GlobalVariable Property DomMoodGlobal Auto
GlobalVariable Property ContinueCheckPendingGlobal Auto
GlobalVariable Property RitualKindGlobal Auto
GlobalVariable Property RitualSubtypeGlobal Auto
GlobalVariable Property RitualReasonGlobal Auto
Quest Property ActiveTrialQuest Auto
GlobalVariable Property TrialProgressGlobal Auto
GlobalVariable Property TrialTargetGlobal Auto
Topic Property DomSpeechTopic Auto
Topic Property DomSpeechClearTopic Auto
TalkingActivator Property SpeechProxyActivator Auto
GlobalVariable Property SpeechEventGlobal Auto
GlobalVariable Property SpeechToneGlobal Auto
GlobalVariable Property SpeechVariantGlobal Auto
Message Property OOCEmergencyMsg Auto
Message Property ContinuePromptMsg Auto
Message Property ReactionChoiceMsg Auto
Message Property FallbackContractMsg Auto
Message Property FallbackArrangeMsg Auto
Message Property FallbackNegotiateMsg Auto
Message Property FallbackSubMenuMsg Auto
Message Property FallbackMinigameMsg Auto

; --- Cached External Framework Handles ---
zadLibs Property Libs Auto Hidden
zadcLibs Property CLibs Auto Hidden
zadDeviceLists Property DLists Auto Hidden
SexLabFramework Property SexLab Auto Hidden
Faction Property FollowerFaction Auto Hidden

; --- Session State ---
Actor Property ContractDomRef Auto Hidden
Actor _factionDomRef = None
; 0 = Idle, 1 = TravelLoop, 2 = Dedicated
Int Property SessionMode = 0 Auto Hidden
; 0 = Consensual, 1 = NonConsensual (reserved for v2)
Int Property SessionProfile = 0 Auto Hidden
; 0 = Sub-Managed, 1 = Dom-Managed
Int Property RuleManagementMode = 0 Auto Hidden
; 0 = Playful, 1 = Strict
Int Property Tone = 0 Auto Hidden
; 0 = Tease & Flirt, 1 = Bound & Exposed, 2 = Chastity & Discipline
Int Property Strategy = 0 Auto Hidden
; 0 = Pleased, 1 = Neutral, 2 = Pressuring
Int Property DomMood = 1 Auto Hidden
String Property DomTitle = "" Auto Hidden
String Property Safeword = "Red" Auto Hidden

; --- 3 Hard Limits (Always Player-Controlled) ---
Bool Property AllowShock = False Auto Hidden
Bool Property AllowHeavyBondage = True Auto Hidden
Bool Property AllowContraption = True Auto Hidden

; --- Gameplay Preferences ---
Bool Property AutoUndress = True Auto Hidden
Bool Property TravelAllowHeavy = False Auto Hidden
Bool Property TravelPublicTremor = False Auto Hidden
Bool Property DedicatedUseMessageBox = True Auto Hidden
Bool Property TravelUseMessageBox = False Auto Hidden
Bool Property UseSlapDaButt = True Auto Hidden
Bool Property AllowStraponFF = False Auto Hidden
; Material/Color legacy fields (kept synced for DDX fallback when DeviousPlaytime.dll is absent)
Int Property PreferredMaterial = 0 Auto Hidden
Int Property PreferredColor = 0 Auto Hidden
; Dynamic JSON Gear Preset ID (from SKSE/Plugins/DeviousPlaytime/device_preferences.json)
String Property ActivePresetId = "none" Auto Hidden
Bool Property AutoThemeWhenNone = True Auto Hidden
String _sessionThemePresetId = ""
Int Property ActionCooldownSec = 25 Auto Hidden
Int Property PublicShowTargetCount = 3 Auto Hidden
Int Property TravelEnduranceTarget = 5 Auto Hidden
Int Property TravelEnduranceMaxOrgasms = 1 Auto Hidden
Int Property EscapeMaxOrgasms = 1 Auto Hidden
Int Property EscapeMinVibrators = 2 Auto Hidden
Int Property EdgeSurfDuration = 60 Auto Hidden
Int Property OverloadTargetOrgasms = 2 Auto Hidden
Int Property ContraptionDuration = 120 Auto Hidden
Int Property Layer2SliceChance = 35 Auto Hidden
Float Property MasochismMultiplier = 1.0 Auto Hidden
Int Property DedicatedIntervalMin = 20 Auto Hidden
Int Property DedicatedIntervalMax = 30 Auto Hidden
; Travel & Endurance intervals are in IN-GAME MINUTES (10m..720m = 10m..12h; advances with Wait & Fast Travel!)
Int Property TravelIntervalMin = 60 Auto Hidden
Int Property TravelIntervalMax = 120 Auto Hidden
Int Property TravelEnduranceIntervalMin = 30 Auto Hidden
Int Property TravelEnduranceIntervalMax = 60 Auto Hidden
; Default hotkeys: F11 (87) for OOC Safety, Insert (210) for Active Sub Menu
Int Property OOCKey = 87 Auto Hidden
Int Property ActionMenuKey = 210 Auto Hidden

; --- Runtime Control Flags ---
Bool Property ExternalBrainEnabled = False Auto Hidden
Bool Property HasOrgasmPermission = False Auto Hidden
Bool Property IsPunishmentOverload = False Auto Hidden
Bool Property IsPunishmentDenial = False Auto Hidden
Bool Property IsPunishmentContraption = False Auto Hidden
; Monotonic epoch invalidated on EndSession / ResetStuckLocks / TerminateContract (fixes R02/R05)
Int Property SessionEpoch = 1 Auto Hidden

; --- Active Trial Quest Objective Tracking (replaces noisy N/M notifications; token-guarded against Safeword races!) ---
Int _activeTrialObj = -1
Int _lastTrialProg = -1
Int _trialObjToken = 0
Bool _trialRetryPending = False
Int _trialRetryObj = -1
Int _trialRetryProg = 0
Int _trialRetryTarget = 0
Int _trialRetryToken = 0
Int _trialRetryAttempts = 0
Float _trialRetryRem = 0.0

; --- Save Schema Version (fixes R04 migration) ---
Int _schemaVersion = 0

; --- Unified Monotonic Quest Scheduler (fixes R01 & R09: ONLY DPTController registers OnUpdate!) ---
Float _schedLastReal = 0.0
Bool _inSchedulerUpdate = False
Int _schedulerGeneration = 0

Bool _actWatchdog = False
Float _remWatchdog = 0.0
Float _accWatchdog = 0.0

Bool _actDirector = False
Float _remDirector = 0.0
Bool _actDirectorGame = False
Float _targetDirectorGameDay = 0.0

Bool _actMinigame = False
Float _remMinigame = 0.0
Float _accMinigame = 0.0
Bool _actMinigameGame = False
Float _targetMinigameGameDay = 0.0

Bool _actPunish = False
Float _remPunish = 0.0
Float _accPunish = 0.0

Bool _actSlice = False
Float _remSlice = 0.0

Bool _actTamperGame = False
Float _targetTamperGameDay = 0.0
Bool _actTamperRetry = False
Float _remTamperRetry = 0.0

Float _domAbsentSec = 0.0

; --- Mod-Owned DD Vibration Ownership State Machine (fixes R03) ---
Bool _vibOwned = False
Int _vibPendingCount = 0
Int _vibCancelPendingCount = 0
Int _vibPendingEpoch = 0
Float _vibPendingTimeoutRem = 0.0

; --- Sibling Script Accessors ---
DPTConfigLoader Function GetConfig()
	Return (Self as Quest) as DPTConfigLoader
EndFunction

DPTDeviceManager Function GetDeviceMgr()
	Return (Self as Quest) as DPTDeviceManager
EndFunction

DPTActionExecutor Function GetExecutor()
	Return (Self as Quest) as DPTActionExecutor
EndFunction

DPTPlayerMenu Function GetMenuMgr()
	Return (Self as Quest) as DPTPlayerMenu
EndFunction

DPTDirector Function GetDirector()
	Return (Self as Quest) as DPTDirector
EndFunction

DPTMinigameManager Function GetMinigameMgr()
	Return (Self as Quest) as DPTMinigameManager
EndFunction

DPTAnimationAdapter Function GetAnimAdapter()
	Return (Self as Quest) as DPTAnimationAdapter
EndFunction

Event OnInit()
	_schemaVersion = 8
	_schedLastReal = Utility.GetCurrentRealTime()
	RefreshExternalAPIs()
	CheckMechanicsVersion()
	GetConfig().ReloadAll()
	GetDeviceMgr().EnsureArrays()
	SyncGlobals()
	GetMenuMgr().RefreshHotkeys()
	GetDirector().RegisterCoreEvents()
	GetAnimAdapter().RegisterSliceHooks()
	RegisterVibrationEvents()
	RegisterDeviceRemovalEvent()
EndEvent

; Fixes R17: invoked exclusively via DPTPlayerAlias -> DPTMCM.OnGameReload() -> Ctrl().OnGameReload()
Function OnGameReload()
	_schedulerGeneration += 1
	GetDirector().InvalidateTamperExecution()
	ClearTamperTimer()
	_inSchedulerUpdate = False
	_schedLastReal = Utility.GetCurrentRealTime()
	; Clear stale cross-load queued vibration counters (DD ModEvent queue does not survive game reload)
	_vibPendingCount = 0
	_vibCancelPendingCount = 0
	_vibPendingTimeoutRem = 0.0

	RefreshExternalAPIs()
	CheckMechanicsVersion()
	GetConfig().ReloadAll()
	MigrateIfNeeded()
	SyncGlobals()
	GetMinigameMgr().ResyncCoreLocksOnReload()
	GetMenuMgr().RefreshHotkeys()
	GetMenuMgr().ResetEphemeralCooldowns()
	GetDirector().RegisterCoreEvents()
	GetDirector().ResetEphemeralCooldowns()
	GetAnimAdapter().RegisterSliceHooks()
	GetAnimAdapter().OnGameReloadReset()
	GetDirector().RestoreReward()
	RegisterVibrationEvents()
	RegisterDeviceRemovalEvent()
	GetDeviceMgr().ResetEphemeralUnlockTokens()
	GetExecutor().CheckStatusTimers(0.0)
	GetDeviceMgr().RetryPendingReturns()
	ScheduleNextWakeup()
EndFunction

; Fixes R04: explicit versioned migration for saves upgrading from pre-v2 / v2 -> v3
Function MigrateIfNeeded()
	GetDeviceMgr().EnsureArrays()
	If _schemaVersion < 2
		; Reconcile active flags from legacy saves where new _act* scheduler flags defaulted to False
		If GetMinigameMgr().IsActive() && !_actMinigame
			SessionEpoch += 1
			GetMinigameMgr().CancelAll(True)
			ClearAllRuntimeLocks()
			GetDeviceMgr().RestorePunishmentSwaps()
			GetDeviceMgr().ReleaseContraption(True)
		EndIf

		If GetMinigameMgr().IsPunishmentRunning() && !_actPunish
			SessionEpoch += 1
			GetMinigameMgr().CancelAll(True)
			ClearAllRuntimeLocks()
			GetDeviceMgr().RestorePunishmentSwaps()
			GetDeviceMgr().ReleaseContraption(True)
		EndIf

		If SessionMode != 0
			If !_actWatchdog
				_actWatchdog = True
				_remWatchdog = 10.0
				_accWatchdog = 0.0
			EndIf
			If GetDirector().IsRunning() && !_actDirector
				GetDirector().ScheduleNextBeat()
			EndIf
		EndIf
		_schemaVersion = 2
	EndIf

	If PreferredMaterial >= 6
		; Legacy Latex (6) merged into lore-friendly Ebonite (2)
		PreferredMaterial = 2
	EndIf
	If _schemaVersion < 4
		; Migrate previous Dedicated beat defaults (25..60s or 12..24s) to comfortable 20..30s pacing
		If (DedicatedIntervalMin == 25 && DedicatedIntervalMax == 60) || (DedicatedIntervalMin == 12 && DedicatedIntervalMax == 24)
			DedicatedIntervalMin = 20
			DedicatedIntervalMax = 30
		EndIf
		_schemaVersion = 4
	EndIf
	If _schemaVersion < 5
		; Migrate legacy Material+Color dropdown choices to dynamic JSON ActivePresetId
		If ActivePresetId == "" || ActivePresetId == "none"
			If PreferredMaterial == 2
				If PreferredColor == 3
					ActivePresetId = "ebonite_red"
				ElseIf PreferredColor == 2
					ActivePresetId = "ebonite_white"
				Else
					ActivePresetId = "ebonite_black"
				EndIf
			ElseIf PreferredMaterial == 1
				If PreferredColor == 3
					ActivePresetId = "leather_red"
				ElseIf PreferredColor == 2
					ActivePresetId = "leather_white"
				Else
					ActivePresetId = "leather_black"
				EndIf
			ElseIf PreferredMaterial == 3 || PreferredMaterial == 4
				ActivePresetId = "metal_iron"
			ElseIf PreferredMaterial == 5
				ActivePresetId = "rope"
			Else
				ActivePresetId = "none"
			EndIf
		EndIf
		AutoThemeWhenNone = True
		_schemaVersion = 5
	EndIf
	If _schemaVersion < 6
		If EscapeMinVibrators < 1 || EscapeMinVibrators > 4
			EscapeMinVibrators = 2
		EndIf
		_schemaVersion = 6
	EndIf
	If _schemaVersion < 7
		If TravelEnduranceMaxOrgasms < 1
			TravelEnduranceMaxOrgasms = 1
		EndIf
		_schemaVersion = 7
	EndIf
	If _schemaVersion < 8
		; Migrate legacy real-second TravelInterval (180..360s) to in-game minutes (60..120m) & init Endurance game-min defaults
		If TravelIntervalMin == 180 && TravelIntervalMax == 360
			TravelIntervalMin = 60
			TravelIntervalMax = 120
		EndIf
		If TravelIntervalMin < 10 || TravelIntervalMin > 720
			TravelIntervalMin = 60
		EndIf
		If TravelIntervalMax < TravelIntervalMin || TravelIntervalMax > 720
			TravelIntervalMax = 120
			If TravelIntervalMax < TravelIntervalMin
				TravelIntervalMax = TravelIntervalMin
			EndIf
		EndIf
		If TravelEnduranceIntervalMin < 10 || TravelEnduranceIntervalMin > 720
			TravelEnduranceIntervalMin = 30
		EndIf
		If TravelEnduranceIntervalMax < TravelEnduranceIntervalMin || TravelEnduranceIntervalMax > 720
			TravelEnduranceIntervalMax = 60
			If TravelEnduranceIntervalMax < TravelEnduranceIntervalMin
				TravelEnduranceIntervalMax = TravelEnduranceIntervalMin
			EndIf
		EndIf
		; Migrate any currently running legacy real-time Travel / Endurance timers onto game-time deadlines!
		If SessionMode == 1 && _actDirector && !_actDirectorGame
			_actDirector = False
			_remDirector = 0.0
			SetDirectorGameTimer(Utility.RandomFloat(TravelIntervalMin as Float, TravelIntervalMax as Float))
		EndIf
		If GetMinigameMgr().IsTravelEnduranceActive() && _actMinigame && !_actMinigameGame
			_actMinigame = False
			_remMinigame = 0.0
			_accMinigame = 0.0
			SetMinigameGameTimer(Utility.RandomFloat(TravelEnduranceIntervalMin as Float, TravelEnduranceIntervalMax as Float))
		EndIf
		_schemaVersion = 8
	EndIf
EndFunction

Function SyncLegacyMaterialColorFromPreset(String asPresetId)
	If asPresetId == "ebonite_black"
		PreferredMaterial = 2
		PreferredColor = 1
	ElseIf asPresetId == "ebonite_red"
		PreferredMaterial = 2
		PreferredColor = 3
	ElseIf asPresetId == "ebonite_white"
		PreferredMaterial = 2
		PreferredColor = 2
	ElseIf asPresetId == "leather_black"
		PreferredMaterial = 1
		PreferredColor = 1
	ElseIf asPresetId == "leather_red"
		PreferredMaterial = 1
		PreferredColor = 3
	ElseIf asPresetId == "leather_white"
		PreferredMaterial = 1
		PreferredColor = 2
	ElseIf asPresetId == "metal_iron"
		PreferredMaterial = 3
		PreferredColor = 0
	ElseIf asPresetId == "rope"
		PreferredMaterial = 5
		PreferredColor = 0
	Else
		PreferredMaterial = 0
		PreferredColor = 0
	EndIf
EndFunction

Function RollSessionThemePreset()
	If ActivePresetId == "" || ActivePresetId == "none"
		If AutoThemeWhenNone
			If DPTNative.IsScannerReady()
				_sessionThemePresetId = DPTNative.PickRandomAutoThemePreset()
			Else
				Int r = Utility.RandomInt(0, 7)
				If r == 0
					_sessionThemePresetId = "ebonite_black"
				ElseIf r == 1
					_sessionThemePresetId = "ebonite_red"
				ElseIf r == 2
					_sessionThemePresetId = "ebonite_white"
				ElseIf r == 3
					_sessionThemePresetId = "leather_black"
				ElseIf r == 4
					_sessionThemePresetId = "leather_red"
				ElseIf r == 5
					_sessionThemePresetId = "leather_white"
				ElseIf r == 6
					_sessionThemePresetId = "metal_iron"
				Else
					_sessionThemePresetId = "rope"
				EndIf
			EndIf
			SyncLegacyMaterialColorFromPreset(_sessionThemePresetId)
		Else
			_sessionThemePresetId = "none"
			SyncLegacyMaterialColorFromPreset("none")
		EndIf
	Else
		_sessionThemePresetId = ActivePresetId
		SyncLegacyMaterialColorFromPreset(ActivePresetId)
	EndIf
EndFunction

Function ClearSessionThemePreset()
	_sessionThemePresetId = ""
	SyncLegacyMaterialColorFromPreset(ActivePresetId)
EndFunction

String Function GetEffectivePresetId()
	If _sessionThemePresetId != ""
		Return _sessionThemePresetId
	EndIf
	If ActivePresetId != ""
		Return ActivePresetId
	EndIf
	Return "none"
EndFunction

Function RefreshExternalAPIs()
	Libs = Quest.GetQuest("zadQuest") as zadLibs
	CLibs = Quest.GetQuest("zadcQuest") as zadcLibs
	DLists = Quest.GetQuest("zadxQuest") as zadDeviceLists
	SexLab = SexLabUtil.GetAPI()
	FollowerFaction = Game.GetFormFromFile(0x0005C84E, "Skyrim.esm") as Faction
	If PlayerRef == None
		PlayerRef = Game.GetPlayer()
	EndIf
	; Mid-save upgrade safety: resolve newly added ESP forms if a legacy save had them unbound
	If ContractDomFaction == None
		ContractDomFaction = Game.GetFormFromFile(0x0000080B, "DeviousPlaytime.esp") as Faction
	EndIf
	If SessionModeGlobal == None
		SessionModeGlobal = Game.GetFormFromFile(0x00000828, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If MinigameActiveGlobal == None
		MinigameActiveGlobal = Game.GetFormFromFile(0x00000829, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If ToneGlobal == None
		ToneGlobal = Game.GetFormFromFile(0x0000082A, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If StrategyGlobal == None
		StrategyGlobal = Game.GetFormFromFile(0x0000082B, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If RuleModeGlobal == None
		RuleModeGlobal = Game.GetFormFromFile(0x0000082C, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If SafewordGlobal == None
		SafewordGlobal = Game.GetFormFromFile(0x0000082D, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If TitleCustomGlobal == None
		TitleCustomGlobal = Game.GetFormFromFile(0x0000082E, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If DomMoodGlobal == None
		DomMoodGlobal = Game.GetFormFromFile(0x0000082F, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If ContinueCheckPendingGlobal == None
		ContinueCheckPendingGlobal = Game.GetFormFromFile(0x00000833, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If RitualKindGlobal == None
		RitualKindGlobal = Game.GetFormFromFile(0x000008A0, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If RitualSubtypeGlobal == None
		RitualSubtypeGlobal = Game.GetFormFromFile(0x000008A1, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If RitualReasonGlobal == None
		RitualReasonGlobal = Game.GetFormFromFile(0x000008A2, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If ActiveTrialQuest == None
		ActiveTrialQuest = Game.GetFormFromFile(0x000008E2, "DeviousPlaytime.esp") as Quest
	EndIf
	If TrialProgressGlobal == None
		TrialProgressGlobal = Game.GetFormFromFile(0x000008E0, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If TrialTargetGlobal == None
		TrialTargetGlobal = Game.GetFormFromFile(0x000008E1, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	; Fixes #24: recover speech topic, proxy activator, and speech globals on legacy saves!
	If DomSpeechTopic == None
		DomSpeechTopic = Game.GetFormFromFile(0x00000831, "DeviousPlaytime.esp") as Topic
	EndIf
	If DomSpeechClearTopic == None
		DomSpeechClearTopic = Game.GetFormFromFile(0x0000083E, "DeviousPlaytime.esp") as Topic
	EndIf
	If SpeechProxyActivator == None
		SpeechProxyActivator = Game.GetFormFromFile(0x00000832, "DeviousPlaytime.esp") as TalkingActivator
	EndIf
	If SpeechEventGlobal == None
		SpeechEventGlobal = Game.GetFormFromFile(0x0000080D, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If SpeechToneGlobal == None
		SpeechToneGlobal = Game.GetFormFromFile(0x0000080E, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
	If SpeechVariantGlobal == None
		SpeechVariantGlobal = Game.GetFormFromFile(0x0000080F, "DeviousPlaytime.esp") as GlobalVariable
	EndIf
EndFunction

Function RegisterVibrationEvents()
	RegisterForModEvent("DeviceVibrateEffectStart", "OnDDVibrateStart")
	RegisterForModEvent("DeviceVibrateEffectStop", "OnDDVibrateStop")
EndFunction

Function RegisterDeviceRemovalEvent()
	RegisterForModEvent("DDI_DeviceRemoved", "OnDDDeviceRemoved")
EndFunction

Event OnDDDeviceRemoved(Form akInvForm, Form akSlotKwForm, Form akActorForm)
	If SessionMode == 0 || ContractDomRef == None || PlayerRef == None
		Return
	EndIf
	Actor target = akActorForm as Actor
	If target != PlayerRef
		Return
	EndIf
	Armor invDev = akInvForm as Armor
	If invDev == None
		Return
	EndIf
	Keyword slotKw = akSlotKwForm as Keyword
	GetDirector().OnPlayerDeviceRemoved(invDev, slotKw)
EndEvent

; --- Mod-Owned Vibration Request & Conservative Ownership Tracking (fixes R03 & #05) ---
Bool Function RequestModVibration(Int aiStrength, Int aiDuration, Bool abTeaseOnly = True, Bool abSilent = False, Int aiExpectedEpoch = -1)
	If aiExpectedEpoch >= 0 && aiExpectedEpoch != SessionEpoch
		Return False
	EndIf
	If Libs == None || PlayerRef == None || !GetDeviceMgr().HasVibratingDevice()
		Return False
	EndIf
	; Fixes #05: Never preempt an active external (non-mod-owned) vibration!
	If Libs.IsVibrating(PlayerRef) && !_vibOwned && _vibPendingCount == 0
		Return False
	EndIf
	_vibPendingCount += 1
	_vibPendingEpoch = SessionEpoch
	; Cover DD's up-to-30s replacement wait window so cancelled in-flight requests never escape as "external"
	_vibPendingTimeoutRem = 32.0
	Libs.VibrateEffectAsync(PlayerRef, aiStrength, aiDuration, abTeaseOnly, abSilent)
	If !_inSchedulerUpdate
		ScheduleNextWakeup()
	EndIf
	Return True
EndFunction

Bool Function IsModVibrationActiveOrPending()
	Return _vibOwned || (_vibPendingCount > _vibCancelPendingCount)
EndFunction

Event OnDDVibrateStart(String asEventName, String asStrArg, Float afNumArg, Form akSender)
	If PlayerRef == None || asStrArg != PlayerRef.GetLeveledActorBase().GetName()
		Return
	EndIf
	If _vibPendingCount > 0
		_vibPendingCount -= 1
		If _vibPendingCount == 0
			_vibPendingTimeoutRem = 0.0
		EndIf
		If _vibCancelPendingCount > 0
			_vibCancelPendingCount -= 1
			_vibOwned = False
			If Libs != None
				Libs.StopVibrating(PlayerRef)
			EndIf
			Return
		EndIf
		If _vibPendingEpoch != SessionEpoch
			_vibOwned = False
			If Libs != None
				Libs.StopVibrating(PlayerRef)
			EndIf
			Return
		EndIf
		_vibOwned = True
		GetMinigameMgr().OnModVibrationStarted()
	Else
		; External mod started or overwrote vibration -> relinquish ownership so DPT never interrupts it!
		_vibOwned = False
	EndIf
EndEvent

Event OnDDVibrateStop(String asEventName, String asStrArg, Float afNumArg, Form akSender)
	If PlayerRef == None || asStrArg != PlayerRef.GetLeveledActorBase().GetName()
		Return
	EndIf
	_vibOwned = False
	GetMinigameMgr().OnModVibrationStopped()
EndEvent

Bool Function RewardVibrationBusy()
	; A stop for a replaced pulse must not settle a queued reward.
	If _vibPendingCount > _vibCancelPendingCount
		Return True
	EndIf
	Return _vibOwned && Libs != None && Libs.IsVibrating(PlayerRef)
EndFunction

Function StopModVibrations()
	If _vibPendingCount > _vibCancelPendingCount
		_vibCancelPendingCount = _vibPendingCount
	EndIf
	If _vibOwned
		_vibOwned = False
		If Libs != None && PlayerRef != None && Libs.IsVibrating(PlayerRef)
			Libs.StopVibrating(PlayerRef)
		EndIf
	EndIf
EndFunction

Function SyncGlobals()
	If ContractDomFaction != None
		If _factionDomRef != None && _factionDomRef != ContractDomRef
			_factionDomRef.RemoveFromFaction(ContractDomFaction)
			_factionDomRef = None
		EndIf
		If ContractDomRef != None
			If !ContractDomRef.IsInFaction(ContractDomFaction)
				ContractDomRef.AddToFaction(ContractDomFaction)
			EndIf
			_factionDomRef = ContractDomRef
		EndIf
	EndIf
	If ContractActiveGlobal != None
		If ContractDomRef != None
			ContractActiveGlobal.SetValue(1.0)
		Else
			ContractActiveGlobal.SetValue(0.0)
		EndIf
	EndIf
	If SessionModeGlobal != None
		SessionModeGlobal.SetValue(SessionMode as Float)
	EndIf
	If MinigameActiveGlobal != None
		If GetMinigameMgr().IsActive() || GetMinigameMgr().IsPunishmentRunning() || IsPunishmentActive() || GetDirector().IsAnyRitualOrContinuePending()
			MinigameActiveGlobal.SetValue(1.0)
		Else
			MinigameActiveGlobal.SetValue(0.0)
		EndIf
	EndIf
	If ToneGlobal != None
		ToneGlobal.SetValue(Tone as Float)
	EndIf
	If StrategyGlobal != None
		StrategyGlobal.SetValue(Strategy as Float)
	EndIf
	If RuleModeGlobal != None
		RuleModeGlobal.SetValue(RuleManagementMode as Float)
	EndIf
	If SafewordGlobal != None
		If Safeword == "Mercy"
			SafewordGlobal.SetValue(1.0)
		ElseIf Safeword == "Sovngarde"
			SafewordGlobal.SetValue(2.0)
		Else
			SafewordGlobal.SetValue(0.0)
		EndIf
	EndIf
	If TitleCustomGlobal != None
		If DomTitle != ""
			TitleCustomGlobal.SetValue(1.0)
		Else
			TitleCustomGlobal.SetValue(0.0)
		EndIf
	EndIf
	If DomMoodGlobal != None
		DomMoodGlobal.SetValue(DomMood as Float)
	EndIf
	If ContinueCheckPendingGlobal != None
		If SessionMode == 2 && GetDirector().IsPromptingContinue()
			ContinueCheckPendingGlobal.SetValue(1.0)
		Else
			ContinueCheckPendingGlobal.SetValue(0.0)
		EndIf
	EndIf
	If RitualKindGlobal != None && RitualSubtypeGlobal != None && RitualReasonGlobal != None
		DPTDirector dir = GetDirector()
		If ContractDomRef != None && dir.GetPendingRitualKind() > 0
			RitualKindGlobal.SetValue(dir.GetPendingRitualKind() as Float)
			RitualSubtypeGlobal.SetValue(dir.GetPendingRitualSubtype() as Float)
			RitualReasonGlobal.SetValue(dir.GetPendingRitualReason() as Float)
		Else
			RitualKindGlobal.SetValue(0.0)
			RitualSubtypeGlobal.SetValue(0.0)
			RitualReasonGlobal.SetValue(0.0)
		EndIf
	EndIf
	If PublicShowGlobal != None
		If GetMinigameMgr().IsPublicShowAcceptingNpcs() && GetExecutor().IsInTownOrInn()
			PublicShowGlobal.SetValue(1.0)
		Else
			PublicShowGlobal.SetValue(0.0)
		EndIf
	EndIf
EndFunction

; --- Native Dialogue Negotiation Setters (run on Begin Fragment so TCLT updates immediately) ---
Function SetToneFromDialogue(Int aiTone)
	Tone = aiTone
	SyncGlobals()
EndFunction

Function SetStrategyFromDialogue(Int aiStrategy)
	Strategy = aiStrategy
	SyncGlobals()
EndFunction

Function SetRuleModeFromDialogue(Int aiMode)
	RuleManagementMode = aiMode
	SyncGlobals()
EndFunction

Function SetTitleCustomFromDialogue(Actor akDom, Bool abCustom)
	If abCustom && akDom != None
		DomTitle = akDom.GetDisplayName()
	Else
		DomTitle = ""
	EndIf
	SyncGlobals()
EndFunction

Function SetSafewordFromDialogue(String asSafeword)
	Safeword = asSafeword
	SyncGlobals()
EndFunction

; --- Unified Monotonic Scheduler (fixes R01 & R09) ---
; Single entry point that settles elapsed real time into ALL active countdowns & accumulators.
Function FlushElapsedTime()
	Float now = Utility.GetCurrentRealTime()
	If _schedLastReal <= 0.0
		_schedLastReal = now
		Return
	EndIf
	Float dt = now - _schedLastReal
	_schedLastReal = now
	If dt <= 0.0
		Return
	EndIf
	If dt > 45.0
		; Guard against long ESC-menu pauses or process-restart jumps (preserves real 1-45s Papyrus callback durations)
		dt = 1.0
	EndIf

	; 1. Tick status effects & all cooldowns
	GetExecutor().CheckStatusTimers(dt)
	GetMenuMgr().TickCooldown(dt)
	GetDirector().TickCooldowns(dt)
	GetAnimAdapter().TickCooldown(dt)

	; 2. Tick pending vibration timeout guard
	If _vibPendingTimeoutRem > 0.0
		_vibPendingTimeoutRem -= dt
		If _vibPendingTimeoutRem <= 0.0
			_vibPendingTimeoutRem = 0.0
			_vibPendingCount = 0
			_vibCancelPendingCount = 0
		EndIf
	EndIf

	; 3. Advance all active scheduled tasks without dropping time
	If _actSlice
		_remSlice -= dt
		If _remSlice < 0.0
			_remSlice = 0.0
		EndIf
	EndIf
	If _actTamperRetry
		_remTamperRetry -= dt
		If _remTamperRetry < 0.0
			_remTamperRetry = 0.0
		EndIf
	EndIf
	If _actPunish
		_remPunish -= dt
		_accPunish += dt
		If _remPunish < 0.0
			_remPunish = 0.0
		EndIf
	EndIf
	If _actMinigame
		_remMinigame -= dt
		_accMinigame += dt
		If _remMinigame < 0.0
			_remMinigame = 0.0
		EndIf
	EndIf
	If _actWatchdog
		_remWatchdog -= dt
		_accWatchdog += dt
		If _remWatchdog < 0.0
			_remWatchdog = 0.0
		EndIf
	EndIf
	If _actDirector
		_remDirector -= dt
		If _remDirector < 0.0
			_remDirector = 0.0
		EndIf
	EndIf
	If _trialRetryPending
		_trialRetryRem -= dt
		If _trialRetryRem < 0.0
			_trialRetryRem = 0.0
		EndIf
	EndIf
EndFunction

; --- Fixes #17: ALWAYS settle elapsed time BEFORE arming a new timer so callback wait time is never deducted from it! ---
Function SetDirectorTimer(Float afSeconds)
	FlushElapsedTime()
	_actDirector = True
	_remDirector = afSeconds
	_actDirectorGame = False
	_targetDirectorGameDay = 0.0
	If !_inSchedulerUpdate
		ScheduleNextWakeup()
	EndIf
EndFunction

Function SetDirectorGameTimer(Float afGameMinutes)
	FlushElapsedTime()
	_actDirector = False
	_remDirector = 0.0
	_actDirectorGame = True
	Float mins = afGameMinutes
	If mins < 1.0
		mins = 1.0
	EndIf
	_targetDirectorGameDay = Utility.GetCurrentGameTime() + (mins / 1440.0)
	If !_inSchedulerUpdate
		ScheduleNextWakeup()
	EndIf
EndFunction

Function ClearDirectorTimer()
	_actDirector = False
	_remDirector = 0.0
	_actDirectorGame = False
	_targetDirectorGameDay = 0.0
EndFunction

Function SetMinigameTimer(Float afSeconds, Bool abResetAccumulator = False)
	FlushElapsedTime()
	_actMinigame = True
	_remMinigame = afSeconds
	_actMinigameGame = False
	_targetMinigameGameDay = 0.0
	If abResetAccumulator
		_accMinigame = 0.0
	EndIf
	If !_inSchedulerUpdate
		ScheduleNextWakeup()
	EndIf
EndFunction

Function SetMinigameGameTimer(Float afGameMinutes)
	FlushElapsedTime()
	_actMinigame = False
	_remMinigame = 0.0
	_accMinigame = 0.0
	_actMinigameGame = True
	Float mins = afGameMinutes
	If mins < 1.0
		mins = 1.0
	EndIf
	_targetMinigameGameDay = Utility.GetCurrentGameTime() + (mins / 1440.0)
	If !_inSchedulerUpdate
		ScheduleNextWakeup()
	EndIf
EndFunction

Function ClearMinigameTimer()
	_actMinigame = False
	_remMinigame = 0.0
	_accMinigame = 0.0
	_actMinigameGame = False
	_targetMinigameGameDay = 0.0
EndFunction

Function SetPunishTimer(Float afSeconds, Bool abResetAccumulator = False)
	FlushElapsedTime()
	_actPunish = True
	_remPunish = afSeconds
	If abResetAccumulator
		_accPunish = 0.0
	EndIf
	If !_inSchedulerUpdate
		ScheduleNextWakeup()
	EndIf
EndFunction

Function ClearPunishTimer()
	_actPunish = False
	_remPunish = 0.0
	_accPunish = 0.0
EndFunction

Function SetSliceTimer(Float afSeconds)
	FlushElapsedTime()
	_actSlice = True
	_remSlice = afSeconds
	If !_inSchedulerUpdate
		ScheduleNextWakeup()
	EndIf
EndFunction

Function ClearSliceTimer()
	_actSlice = False
	_remSlice = 0.0
EndFunction

Function SetTamperGameTimer(Float afGameMinutes = 1.0)
	FlushElapsedTime()
	Float minutes = afGameMinutes
	If minutes < 0.1
		minutes = 0.1
	EndIf
	_actTamperRetry = False
	_remTamperRetry = 0.0
	_actTamperGame = True
	_targetTamperGameDay = Utility.GetCurrentGameTime() + (minutes / 1440.0)
	If !_inSchedulerUpdate
		ScheduleNextWakeup()
	EndIf
EndFunction

Function SetTamperRetryTimer(Float afSeconds = 1.0)
	FlushElapsedTime()
	_actTamperGame = False
	_targetTamperGameDay = 0.0
	_actTamperRetry = True
	_remTamperRetry = afSeconds
	If !_inSchedulerUpdate
		ScheduleNextWakeup()
	EndIf
EndFunction

Function ClearTamperTimer()
	_actTamperGame = False
	_targetTamperGameDay = 0.0
	_actTamperRetry = False
	_remTamperRetry = 0.0
EndFunction

Bool Function IsTamperTimerActive()
	Return _actTamperGame || _actTamperRetry
EndFunction

Function NotifyStatusTimerActive()
	If !_inSchedulerUpdate
		FlushElapsedTime()
		ScheduleNextWakeup()
	EndIf
EndFunction

; Pure wakeup scheduler: NEVER overwrites _schedLastReal!
Function ScheduleNextWakeup()
	Float nextWait = 9999.0
	If SessionMode != 0
		If !_actWatchdog
			_actWatchdog = True
			_remWatchdog = 10.0
			_accWatchdog = 0.0
		EndIf
		If _remWatchdog < nextWait
			nextWait = _remWatchdog
		EndIf
	Else
		_actWatchdog = False
		_remWatchdog = 0.0
		_accWatchdog = 0.0
	EndIf

	If _actDirector && _remDirector < nextWait
		nextWait = _remDirector
	EndIf
	If _actDirectorGame && 5.0 < nextWait
		nextWait = 5.0
	EndIf
	If _actMinigame && _remMinigame < nextWait
		nextWait = _remMinigame
	EndIf
	If _actMinigameGame && 5.0 < nextWait
		nextWait = 5.0
	EndIf
	If _actPunish && _remPunish < nextWait
		nextWait = _remPunish
	EndIf
	If _actSlice && _remSlice < nextWait
		nextWait = _remSlice
	EndIf
	If _actTamperGame && 0.5 < nextWait
		nextWait = 0.5
	EndIf
	If _actTamperRetry && _remTamperRetry < nextWait
		nextWait = _remTamperRetry
	EndIf
	If _trialRetryPending && _trialRetryRem < nextWait
		nextWait = _trialRetryRem
	EndIf

	Float statusNext = GetExecutor().GetNextStatusExpiry()
	If statusNext > 0.0 && statusNext < nextWait
		nextWait = statusNext
	EndIf

	; Fixes R09: include active menu cooldown even while in Idle!
	Float menuCd = GetMenuMgr().GetCooldownRemaining()
	If menuCd > 0.0 && menuCd < nextWait
		nextWait = menuCd
	EndIf

	If _vibPendingTimeoutRem > 0.0 && _vibPendingTimeoutRem < nextWait
		nextWait = _vibPendingTimeoutRem
	EndIf

	If HasOrgasmPermission && nextWait > 0.5
		nextWait = 0.5
	EndIf
	Float speechNext = GetAnimAdapter().GetNextSpeechTimer()
	If speechNext > 0.0 && speechNext < nextWait
		nextWait = speechNext
	EndIf

	If nextWait < 9999.0
		Float minimumWait = 0.25
		If _actTamperRetry && _remTamperRetry <= 0.2
			minimumWait = 0.2
		EndIf
		If nextWait < minimumWait
			nextWait = minimumWait
		EndIf
		If nextWait > 10.0
			nextWait = 10.0
		EndIf
		RegisterForSingleUpdate(nextWait)
	EndIf
EndFunction

Event OnUpdate()
	Int generation = _schedulerGeneration
	_inSchedulerUpdate = True
	FlushElapsedTime()

	; 0. Auto-clear lingering TalkingActivator subtitles once their display window expires
	If GetAnimAdapter().NeedsSpeechClear()
		GetAnimAdapter().ClearActiveSpeech()
	EndIf

	; A travel deadline can be hours away. Reuse its existing five-second wakeup.
	If _actMinigameGame
		GetMinigameMgr().CancelIfMeterUnavailable()
	EndIf

	; 0b. Retry deferred ActiveTrialQuest start if previous Stop() was still completing
	If _trialRetryPending && _trialRetryRem <= 0.05
		Int rObj = _trialRetryObj
		Int rProg = _trialRetryProg
		Int rTgt = _trialRetryTarget
		Int rTok = _trialRetryToken
		Int rAtt = _trialRetryAttempts
		_trialRetryPending = False
		_trialRetryRem = 0.0
		If rTok == _trialObjToken
			StartTrialObjectiveInternal(rObj, rProg, rTgt, rTok, rAtt)
		EndIf
	EndIf

	; 1. Tick slice progress (highest priority short tick)
	If _actSlice && _remSlice <= 0.05
		_actSlice = False
		_remSlice = 0.0
		GetAnimAdapter().TickSlice()
	EndIf

	; 2. Tick punishment loop with its TRUE accumulated elapsed time (fixes R01)
	If _actPunish && _remPunish <= 0.05
		Float punishElapsed = _accPunish
		_accPunish = 0.0
		_actPunish = False
		_remPunish = 0.0
		If punishElapsed < 0.1
			punishElapsed = 0.1
		EndIf
		GetMinigameMgr().TickPunishment(punishElapsed)
	EndIf

	; 3. Tick active minigame with its TRUE accumulated elapsed time (fixes R01) or game-time deadline
	If _actMinigame && _remMinigame <= 0.05
		Float mgElapsed = _accMinigame
		_accMinigame = 0.0
		_actMinigame = False
		_remMinigame = 0.0
		If mgElapsed < 0.1
			mgElapsed = 0.1
		EndIf
		GetMinigameMgr().TickMinigame(mgElapsed)
	ElseIf _actMinigameGame && Utility.GetCurrentGameTime() >= _targetMinigameGameDay
		_actMinigameGame = False
		_targetMinigameGameDay = 0.0
		GetMinigameMgr().TickMinigame(1.0)
	EndIf

	; Check pending tampering before another Director beat can start.
	If generation != _schedulerGeneration
		Return
	EndIf
	If (_actTamperGame && Utility.GetCurrentGameTime() >= _targetTamperGameDay) || (_actTamperRetry && _remTamperRetry <= 0.05)
		ClearTamperTimer()
		GetDirector().TickTamper()
		If generation != _schedulerGeneration
			Return
		EndIf
	EndIf

	; 4. Tick session watchdog with its TRUE accumulated elapsed time (fixes R01)
	If _actWatchdog && _remWatchdog <= 0.05
		Float wdElapsed = _accWatchdog
		_accWatchdog = 0.0
		_remWatchdog = 10.0
		If wdElapsed < 0.1
			wdElapsed = 0.1
		EndIf
		RunSessionWatchdog(wdElapsed)
	EndIf

	; 5. Tick director beat (real-time for Dedicated, game-time for Travel Loop)
	If _actDirector && _remDirector <= 0.05
		_actDirector = False
		_remDirector = 0.0
		GetDirector().TickDirector()
	ElseIf _actDirectorGame && Utility.GetCurrentGameTime() >= _targetDirectorGameDay
		_actDirectorGame = False
		_targetDirectorGameDay = 0.0
		GetDirector().TickDirector()
	EndIf

	If HasOrgasmPermission
		GetDirector().TickReward()
	EndIf
	; Settle any time spent inside callbacks before picking next wakeup!
	FlushElapsedTime()
	_inSchedulerUpdate = False
	ScheduleNextWakeup()
EndEvent

Function RunSessionWatchdog(Float afElapsed)
	If SessionMode == 0
		Return
	EndIf
	GetDeviceMgr().RetryPendingReturns()
	If !IsDomValidFollower(ContractDomRef)
		Debug.Notification("Devious Playtime: Partner left your party or is unavailable; ending session safely.")
		EndSession(True, False)
		Return
	EndIf
	If ContractDomRef.GetParentCell() != PlayerRef.GetParentCell()
		_domAbsentSec += afElapsed
		If _domAbsentSec >= GetConfig().GetIniFloat("General", "fDomAbsentEndSessionSec", 180.0)
			Debug.Notification("Devious Playtime: Partner separated too long; ending session safely.")
			EndSession(True, False)
			Return
		EndIf
	Else
		_domAbsentSec = 0.0
	EndIf
	If SessionMode == 1 && TravelPublicTremor
		GetExecutor().UpdatePublicTremorState()
	EndIf
EndFunction

String Function GetDomName()
	If ContractDomRef != None
		Return ContractDomRef.GetDisplayName()
	EndIf
	Return "Your partner"
EndFunction

String Function GetEffectiveTitle()
	If DomTitle != ""
		Return DomTitle
	EndIf
	If ContractDomRef != None && ContractDomRef.GetActorBase().GetSex() == 0
		Return "Master"
	EndIf
	Return "Mistress"
EndFunction

String Function GetStrategyKey()
	If Strategy == 1
		Return "bound_exposed"
	ElseIf Strategy == 2
		Return "chastity_discipline"
	EndIf
	Return "tease_flirt"
EndFunction

String Function GetMaterialTag()
	If PreferredMaterial == 1
		Return "leather"
	ElseIf PreferredMaterial == 2
		Return "ebonite"
	ElseIf PreferredMaterial == 3
		Return "metal"
	ElseIf PreferredMaterial == 4
		Return "iron"
	ElseIf PreferredMaterial == 5
		Return "rope"
	EndIf
	Return ""
EndFunction

String Function GetMaterialAltTag()
	If PreferredMaterial == 2
		Return "latex"
	EndIf
	Return ""
EndFunction

String Function GetColorTag()
	If PreferredColor == 1
		Return "black"
	ElseIf PreferredColor == 2
		Return "white"
	ElseIf PreferredColor == 3
		Return "red"
	EndIf
	Return ""
EndFunction

Bool Function IsPlayerGagged()
	If Libs == None || PlayerRef == None
		Return False
	EndIf
	Return PlayerRef.WornHasKeyword(Libs.zad_DeviousGag)
EndFunction

Bool Function IsPlayerOralBlocked()
	If Libs == None || PlayerRef == None
		Return False
	EndIf
	Return PlayerRef.WornHasKeyword(Libs.zad_DeviousGag) && !PlayerRef.WornHasKeyword(Libs.zad_PermitOral)
EndFunction

Bool Function IsDomValidFollower(Actor akDom)
	If akDom == None || akDom.IsDead() || akDom.IsDisabled() || akDom.IsChild()
		Return False
	EndIf
	If FollowerFaction == None
		FollowerFaction = Game.GetFormFromFile(0x0005C84E, "Skyrim.esm") as Faction
	EndIf
	If FollowerFaction != None && akDom.IsInFaction(FollowerFaction)
		Return True
	EndIf
	If akDom.IsPlayerTeammate()
		Return True
	EndIf
	Return False
EndFunction

Bool Function IsDomNearbyForDirector()
	Return IsDomNearby(GetConfig().GetIniFloat("General", "fDomNearbyDistance", 1500.0))
EndFunction

Bool Function IsDomNearby(Float afMaxDist = 2048.0)
	If !IsDomValidFollower(ContractDomRef) || PlayerRef == None
		Return False
	EndIf
	If ContractDomRef.GetParentCell() != PlayerRef.GetParentCell()
		Return False
	EndIf
	Return PlayerRef.GetDistance(ContractDomRef) <= afMaxDist
EndFunction

; --- Dedicated Skyrim Quest Objective Tracker for Minigames & Punishments (token-guarded against Safeword races!) ---
Function StartTrialObjective(Int aiObjId, Int aiProgress, Int aiTarget)
	_trialObjToken += 1
	Int myObjTok = _trialObjToken
	_trialRetryPending = False
	_trialRetryRem = 0.0
	StartTrialObjectiveInternal(aiObjId, aiProgress, aiTarget, myObjTok, 0)
EndFunction

Function StartTrialObjectiveInternal(Int aiObjId, Int aiProgress, Int aiTarget, Int aiObjToken, Int aiAttempt)
	If aiObjToken != _trialObjToken
		Return
	EndIf
	If ActiveTrialQuest == None || TrialProgressGlobal == None || TrialTargetGlobal == None
		RefreshExternalAPIs()
	EndIf
	If ActiveTrialQuest == None || aiObjToken != _trialObjToken
		If aiObjToken == _trialObjToken
			Debug.Notification("Devious Playtime: Trial quest unavailable. Check DeviousPlaytime.esp.")
		EndIf
		Return
	EndIf
	; Wait for any previous async Stop() to finish before Reset()+Start(), checking token after every wait!
	If ActiveTrialQuest.IsRunning() || ActiveTrialQuest.IsStarting() || ActiveTrialQuest.IsStopping()
		ActiveTrialQuest.Stop()
		Int stopTries = 0
		While (ActiveTrialQuest.IsRunning() || ActiveTrialQuest.IsStopping()) && stopTries < 25
			Utility.Wait(0.1)
			If aiObjToken != _trialObjToken
				Return
			EndIf
			stopTries += 1
		EndWhile
	EndIf
	If aiObjToken != _trialObjToken
		Return
	EndIf
	; If quest is STILL stopping after 2.5s, defer cleanly via controller scheduler instead of calling Reset()/Start() mid-stop!
	If ActiveTrialQuest.IsRunning() || ActiveTrialQuest.IsStopping()
		If aiAttempt < 3
			_trialRetryPending = True
			_trialRetryObj = aiObjId
			_trialRetryProg = aiProgress
			_trialRetryTarget = aiTarget
			_trialRetryToken = aiObjToken
			_trialRetryAttempts = aiAttempt + 1
			_trialRetryRem = 1.0
			If !_inSchedulerUpdate
				ScheduleNextWakeup()
			EndIf
		Else
			Debug.Notification("Devious Playtime: Previous trial quest is still closing. Objective unavailable.")
		EndIf
		Return
	EndIf
	ActiveTrialQuest.Reset()
	If TrialProgressGlobal != None
		TrialProgressGlobal.SetValue(aiProgress as Float)
	EndIf
	If TrialTargetGlobal != None
		TrialTargetGlobal.SetValue(aiTarget as Float)
	EndIf
	ActiveTrialQuest.Start()
	Int startTries = 0
	While ActiveTrialQuest.IsStarting() && startTries < 20
		Utility.Wait(0.1)
		If aiObjToken != _trialObjToken
			If ActiveTrialQuest.IsRunning() || ActiveTrialQuest.IsStarting()
				ActiveTrialQuest.Stop()
			EndIf
			Return
		EndIf
		startTries += 1
	EndWhile
	If aiObjToken != _trialObjToken
		If ActiveTrialQuest.IsRunning() || ActiveTrialQuest.IsStarting()
			ActiveTrialQuest.Stop()
		EndIf
		Return
	EndIf
	If !ActiveTrialQuest.IsRunning()
		Debug.Notification("Devious Playtime: Trial quest did not start. Check the quest journal.")
		Return
	EndIf
	If TrialProgressGlobal != None
		ActiveTrialQuest.UpdateCurrentInstanceGlobal(TrialProgressGlobal)
	EndIf
	If TrialTargetGlobal != None
		ActiveTrialQuest.UpdateCurrentInstanceGlobal(TrialTargetGlobal)
	EndIf
	ActiveTrialQuest.SetStage(10)
	ActiveTrialQuest.SetObjectiveDisplayed(aiObjId, True, True)
	ActiveTrialQuest.SetActive(True)
	_activeTrialObj = aiObjId
	_lastTrialProg = aiProgress
EndFunction

Function UpdateTrialObjective(Int aiProgress)
	If ActiveTrialQuest == None || _activeTrialObj < 0 || !ActiveTrialQuest.IsRunning()
		Return
	EndIf
	If aiProgress == _lastTrialProg
		Return
	EndIf
	_lastTrialProg = aiProgress
	If TrialProgressGlobal != None
		TrialProgressGlobal.SetValue(aiProgress as Float)
		ActiveTrialQuest.UpdateCurrentInstanceGlobal(TrialProgressGlobal)
	EndIf
	ActiveTrialQuest.SetObjectiveDisplayed(_activeTrialObj, True, True)
EndFunction

; aiOutcome: 0=Cancel/Hide, 1=Complete, 2=Fail
Function EndTrialObjective(Int aiOutcome = 0)
	_trialObjToken += 1
	_trialRetryPending = False
	_trialRetryRem = 0.0
	If ActiveTrialQuest == None
		_activeTrialObj = -1
		_lastTrialProg = -1
		Return
	EndIf
	If _activeTrialObj >= 0 && ActiveTrialQuest.IsRunning()
		If aiOutcome == 1
			ActiveTrialQuest.SetObjectiveCompleted(_activeTrialObj, True)
			ActiveTrialQuest.SetStage(100)
		ElseIf aiOutcome == 2
			ActiveTrialQuest.SetObjectiveFailed(_activeTrialObj, True)
			ActiveTrialQuest.SetStage(200)
		Else
			ActiveTrialQuest.SetObjectiveDisplayed(_activeTrialObj, False)
		EndIf
	EndIf
	If ActiveTrialQuest.IsRunning() || ActiveTrialQuest.IsStarting()
		ActiveTrialQuest.Stop()
	EndIf
	_activeTrialObj = -1
	_lastTrialProg = -1
EndFunction

Bool Function HasAnyActivePlay()
	Return SessionMode != 0 || GetMinigameMgr().IsActive() || GetMinigameMgr().IsPunishmentRunning() || IsPunishmentActive() || HasOrgasmPermission || GetAnimAdapter().HasActiveOrPendingScene() || GetDirector().IsAnyRitualOrContinuePending()
EndFunction

Function EstablishContract(Actor akDom)
	If !IsDomValidFollower(akDom)
		Return
	EndIf
	; Fixes #03 & #13: Cleanly stop ANY active session, Idle minigame, punishment, or Serve scene before switching Dom!
	If ContractDomRef != None && ContractDomRef != akDom && HasAnyActivePlay()
		EndSession(False, False)
	EndIf
	ContractDomRef = akDom
	DomMood = 1
	_domAbsentSec = 0.0
	SyncGlobals()
	GetDeviceMgr().CacheDomInventory(akDom)
	Debug.Notification("Devious Playtime: Arrangement bound with " + akDom.GetDisplayName() + ".")
EndFunction

Function TerminateContract(Bool abRemoveDevices = False)
	; Fixes #13: Always clean up active/pending scenes even when SessionMode == 0!
	If HasAnyActivePlay()
		EndSession(abRemoveDevices, False)
	Else
		SessionEpoch += 1
		ClearAllRuntimeLocks()
		If abRemoveDevices
			GetDeviceMgr().RestorePunishmentSwaps()
			GetDeviceMgr().ReleaseContraption(True)
			GetDeviceMgr().UnlockAllAppliedDevices()
			GetDeviceMgr().RestoreStrippedArmor()
		EndIf
	EndIf
	ContractDomRef = None
	HasOrgasmPermission = False
	_domAbsentSec = 0.0
	SyncGlobals()
	Debug.Notification("Devious Playtime: Arrangement ended.")
EndFunction

Bool Function StartDedicatedSession()
	If !IsDomValidFollower(ContractDomRef)
		Debug.Notification("Devious Playtime: Contracted Dom must be an active follower.")
		Return False
	EndIf
	; Fixes #03: Refuse mode switch while a minigame, punishment, ritual, or mod scene is actively running!
	If GetMinigameMgr().IsActive() || GetMinigameMgr().IsPunishmentRunning() || IsPunishmentActive() || GetAnimAdapter().HasActiveOrPendingScene() || GetDirector().IsAnyRitualOrContinuePending()
		Debug.Notification("Devious Playtime: Finish or cancel the active challenge or scene before switching modes.")
		Return False
	EndIf
	RefreshExternalAPIs()
	GetConfig().EnsureLoaded()
	FlushElapsedTime()
	SessionEpoch += 1
	GetDirector().StopDirector()
	SessionMode = 2
	HasOrgasmPermission = False
	IsPunishmentOverload = False
	IsPunishmentDenial = False
	IsPunishmentContraption = False
	_domAbsentSec = 0.0
	_actWatchdog = True
	_remWatchdog = 10.0
	_accWatchdog = 0.0
	SyncGlobals()
	GetDeviceMgr().CacheDomInventory(ContractDomRef)
	GetDirector().StartDedicated()
	ScheduleNextWakeup()
	Return True
EndFunction

Bool Function StartTravelLoop()
	If !IsDomValidFollower(ContractDomRef)
		Debug.Notification("Devious Playtime: Contracted Dom must be an active follower.")
		Return False
	EndIf
	; Fixes #03: Refuse mode switch while a minigame, punishment, ritual, or mod scene is actively running!
	If GetMinigameMgr().IsActive() || GetMinigameMgr().IsPunishmentRunning() || IsPunishmentActive() || GetAnimAdapter().HasActiveOrPendingScene() || GetDirector().IsAnyRitualOrContinuePending()
		Debug.Notification("Devious Playtime: Finish or cancel the active challenge or scene before switching modes.")
		Return False
	EndIf
	RefreshExternalAPIs()
	GetConfig().EnsureLoaded()
	FlushElapsedTime()
	SessionEpoch += 1
	GetDirector().StopDirector()
	SessionMode = 1
	HasOrgasmPermission = False
	IsPunishmentOverload = False
	IsPunishmentDenial = False
	IsPunishmentContraption = False
	_domAbsentSec = 0.0
	_actWatchdog = True
	_remWatchdog = 10.0
	_accWatchdog = 0.0
	SyncGlobals()
	GetDeviceMgr().CacheDomInventory(ContractDomRef)
	GetDirector().StartTravel()
	ScheduleNextWakeup()
	Return True
EndFunction

Function TriggerSafeword()
	; Fixes #13: Include active/pending Serve/Reward/Slice scenes in Idle so safeword NEVER ignores them!
	If !HasAnyActivePlay()
		Debug.Notification("Devious Playtime: No active playtime to stop.")
		Return
	EndIf
	Debug.Notification("Safeword used (" + Safeword + ").")
	EndSession(True, True)
EndFunction

Bool Function IsPunishmentActive()
	Return IsPunishmentDenial || IsPunishmentOverload || IsPunishmentContraption
EndFunction

Function ClearAllRuntimeLocks()
	GetDirector().CancelReward()
	ClearSliceTimer()
	StopModVibrations()
	BSSNative.ClearExternalStimulation("dpt_surf")
	BSSNative.ClearExternalStimulation("dpt_sl")
	BSSNative.ClearExternalStimulation("dpt_overload")
	BSSNative.ClearExternalStimulation("dpt_rgl")
	BSSNative.ClearExternalStimulation("dpt_public")
	BSSNative.SetDenialOverride(False)
	BSSNative.SetOrgasmDeferred(False)
	GetAnimAdapter().AbortAllModScenes()
	GetExecutor().ClearAllStatusEffects()
EndFunction

; Fixes R08: single shared retryable OOC reset path (used by OOC Hotkey Menu & MCM)
Function ResetStuckLocksAndAnimations()
	SessionEpoch += 1
	If GetDirector().GetPendingRitualKind() == 2
		GetDirector().ClearAllPendingRituals()
	EndIf
	GetMinigameMgr().CancelAll(True)
	ClearAllRuntimeLocks()
	GetDeviceMgr().RestorePunishmentSwaps()
	GetDeviceMgr().RestoreEscapeWagerSwaps()
	GetDeviceMgr().ReleaseContraption(True)
	GetDeviceMgr().RetryPendingReturns()
	SyncGlobals()
	If SessionMode != 0 && GetDirector().IsRunning()
		GetDirector().ScheduleNextBeat()
	EndIf
	ScheduleNextWakeup()
EndFunction

Function EndSession(Bool abRemoveModDevices, Bool abShowSafewordLine = False, Bool abSpeakClosing = True)
	; Fixes R02/R03/R05/R08: invalidate epoch FIRST so every in-flight wait/action aborts on return!
	SessionEpoch += 1
	ClearTamperTimer()
	GetMinigameMgr().CancelAll(True)
	GetDirector().StopDirector()
	ClearDirectorTimer()
	ClearMinigameTimer()
	ClearPunishTimer()
	ClearSliceTimer()
	_actWatchdog = False
	_remWatchdog = 0.0
	_accWatchdog = 0.0
	ClearAllRuntimeLocks()

	HasOrgasmPermission = False
	IsPunishmentDenial = False
	IsPunishmentOverload = False
	IsPunishmentContraption = False
	SessionMode = 0
	_domAbsentSec = 0.0
	ClearSessionThemePreset()

	GetDeviceMgr().RestorePunishmentSwaps()
	GetDeviceMgr().RestoreEscapeWagerSwaps()
	GetDeviceMgr().ReleaseContraption(True)

	If abRemoveModDevices
		GetDeviceMgr().UnlockAllAppliedDevices()
	Else
		GetDeviceMgr().RetryPendingReturns()
	EndIf
	GetDeviceMgr().RestoreStrippedArmor()
	SyncGlobals()
	ScheduleNextWakeup()

	If abSpeakClosing
		If abShowSafewordLine
			GetAnimAdapter().DomSpeak("safeword", "", 2)
		Else
			GetAnimAdapter().DomSpeak("aftercare", "", 2)
		EndIf
	EndIf
EndFunction

Function ShowOOCEmergencyMenu()
	If OOCEmergencyMsg == None
		ClearAllRuntimeLocks()
		EndSession(True, False)
		Return
	EndIf
	Int choice = OOCEmergencyMsg.Show()
	If choice == 0
		Return
	ElseIf choice == 1
		ResetStuckLocksAndAnimations()
		Debug.Notification("Devious Playtime: Cleared locks, punishment swaps, and stuck animations.")
	ElseIf choice == 2
		EndSession(False, False)
		Debug.Notification("Devious Playtime: Session ended (devices kept).")
	ElseIf choice == 3
		EndSession(True, False)
		Debug.Notification("Devious Playtime: Session ended and mod-applied devices removed.")
	EndIf
EndFunction

Function AdjustMood(Int aiDelta)
	DomMood += aiDelta
	If DomMood < 0
		DomMood = 0
	ElseIf DomMood > 2
		DomMood = 2
	EndIf
	SyncGlobals()
EndFunction

Bool Function HasMechanicsRates()
	; CommonLib packs major, minor, patch and build as 8/8/12/4 bits.
	Return SKSE.GetPluginVersion("DeviousMechanics") >= 0x01010010
EndFunction

Function CheckMechanicsVersion()
	If !HasMechanicsRates()
		Debug.Notification("Devious Playtime requires Devious Mechanics 1.1.1 or later.")
	EndIf
EndFunction

Float Function GetPlayerArousal()
	If HasMechanicsRates()
		Return BSSNative.GetPlayerArousal()
	EndIf
	Return 50.0
EndFunction

Bool Function TrialMeterAvailable(Bool abNotify = False)
	If !HasMechanicsRates()
		If abNotify
			Debug.Notification("Challenge unavailable. Update Devious Mechanics to 1.1.1 or later.")
		EndIf
		Return False
	EndIf
	If BSSNative.GetSetting("OrgasmEnabled") <= 0.0
		If abNotify
			Debug.Notification("Challenge unavailable. Enable the Orgasm System in Devious Mechanics.")
		EndIf
		Return False
	EndIf
	Return True
EndFunction
