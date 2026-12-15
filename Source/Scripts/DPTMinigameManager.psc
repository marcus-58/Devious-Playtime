Scriptname DPTMinigameManager extends Quest

Actor Property PlayerRef Auto

; Monotonic token invalidates any stale in-flight preparation/callback on CancelAll
Int _runToken = 0

; Active minigame: -1=None, 0=Escape, 1=AdventureEndurance, 2=EdgeSurfing, 3=RedGreenLight, 4=PublicShow
Int _activeGame = -1
Bool _startingGame = False
Int _mgOrgasms = 0

; 0: Escape Wager
Armor[] _wagerDevices
Int _wagerCount = 0
Int _wagerLastStillWorn = -1

; 1: Adventure Endurance (count-based N surges)
Int _enduranceDone = 0

; 2: Edge Surfing (Warmup + adaptive controller; strict 65%-95% window)
Bool _surfWarmedUp = False
Float _surfElapsed = 0.0
Float _surfLowSec = 0.0
Int _surfLastK = 0
Bool _surfHighWarned = False

; 3: Red / Green Light (comfortable pacing + 3.5s opening prep + 3.5s per-switch grace + non-blocking sneak)
Int _rglRound = 0
Int _rglTotalRounds = 3
Bool _rglStartedFirstPhase = False
Float _rglPrepRem = 0.0
Bool _rglIsRed = False
Float _rglPhaseRem = 0.0
Float _rglGraceRem = 0.0
Float _rglViolationSec = 0.0
Int _rglGreenPenalties = 0
Bool _rglSneakDone = False

; 4: Public Show (town NPC flirts + sustained town buzz + two-phase final vibration hold before victory!)
Actor[] _publicVisited
Int _publicCount = 0
Bool _publicFinishing = False
Int _publicFinishStage = 0 ; 0=normal, 1=awaiting final vib start (max 32s), 2=final vib running / fallback hold
Bool _publicFinishVibStarted = False
Float _publicFinishRem = 0.0
Int _publicFinishVibSeconds = 16
Float _publicFinishElapsed = 0.0

; Active Punishment state: -1=None, 0=BlackSoulDenial(30s), 1=ForcedOverload(4-slot), 2=SealedContraption(120s)
Int _activePunish = -1
Bool _startingPunish = False
Float _punishRem = 0.0
Float _punishPulseRem = 0.0
Int _overloadOrgasms = 0

DPTController Function Ctrl()
	Return (Self as Quest) as DPTController
EndFunction

Bool Function IsActive()
	Return _activeGame >= 0 || _startingGame
EndFunction

Int Function GetRunToken()
	If _activeGame < 0
		Return -1
	EndIf
	Return _runToken
EndFunction

Bool Function IsEscapeWagerActive()
	Return _activeGame == 0
EndFunction

Bool Function IsTravelEnduranceActive()
	Return _activeGame == 1
EndFunction

Bool Function IsPublicShowActive()
	Return _activeGame == 4
EndFunction

Bool Function IsPublicShowAcceptingNpcs()
	Return _activeGame == 4 && !_publicFinishing
EndFunction

Function OnModVibrationStarted()
	If _activeGame == 4 && _publicFinishing && _publicFinishStage == 1
		_publicFinishVibStarted = True
		_publicFinishStage = 2
		_publicFinishRem = (_publicFinishVibSeconds as Float) + 0.5
		If _publicFinishVibSeconds < 1
			_publicFinishRem = 16.5 ; A final surge queued by an older save.
		EndIf
		_publicFinishElapsed = 0.0
	EndIf
EndFunction

Function OnModVibrationStopped()
	If _activeGame == 4 && _publicFinishing && _publicFinishStage == 2 && _publicFinishVibStarted
		DPTController c = Ctrl()
		If !c.IsModVibrationActiveOrPending()
			FinishMinigame(True, _runToken)
		EndIf
	EndIf
EndFunction

Bool Function FailActiveMinigameForTamper(Int aiExpectedRun, Int aiExpectedEpoch, Int aiExpectedTamperToken)
	DPTController c = Ctrl()
	If !c.GetDirector().IsTamperExecutionCurrent(aiExpectedEpoch, aiExpectedTamperToken) || _activeGame <= 0
		Return False
	EndIf
	Return SettleMinigame(False, aiExpectedRun, aiExpectedEpoch, aiExpectedTamperToken)
EndFunction

Bool Function IsPunishmentRunning()
	Return _activePunish >= 0 || _startingPunish
EndFunction

Int Function ReserveMinigameStart()
	If IsActive() || IsPunishmentRunning()
		Return -1
	EndIf
	_runToken += 1
	_startingGame = True
	Return _runToken
EndFunction

Function ReleaseMinigameStart(Int aiReservation)
	If _runToken == aiReservation && _startingGame
		_startingGame = False
		Ctrl().SyncGlobals()
	EndIf
EndFunction

Function ReservePunishStart()
	_startingPunish = True
EndFunction

Function ResyncCoreLocksOnReload()
	DPTController c = Ctrl()
	If _activePunish == 0 && c.IsPunishmentDenial
		BSSNative.SetDenialOverride(True)
	ElseIf _activePunish == 1 && c.IsPunishmentOverload
		BSSNative.SetDenialOverride(False)
	EndIf
	RefreshCurrentStimulation()
EndFunction

Function RefreshCurrentStimulation()
	If CancelIfMeterUnavailable()
		Return
	EndIf
	DPTController c = Ctrl()
	DPTConfigLoader cfg = c.GetConfig()
	If _activePunish == 0 && _punishRem > 0.0 && c.IsPunishmentDenial && !c.GetDeviceMgr().HasVibratingDevice()
		BSSNative.SetExternalStimulation("dpt_overload", cfg.GetIniFloat("Punishments", "fDenialFallbackStim", 4.5))
	ElseIf _activePunish == 1 && c.IsPunishmentOverload
		BSSNative.SetExternalStimulation("dpt_overload", cfg.GetIniFloat("Punishments", "fOverloadExternalStim", 7.5))
	ElseIf _activeGame == 3 && _rglStartedFirstPhase
		BSSNative.SetExternalStimulation("dpt_rgl", cfg.GetIniFloat("Minigames", "fRglExternalStim", 2.0))
	ElseIf _activeGame == 4 && c.GetExecutor().IsInTownOrInn()
		BSSNative.SetExternalStimulation("dpt_public", cfg.GetIniFloat("Minigames", "fPublicTownAmbientStim", 1.1))
	EndIf
EndFunction

Function CancelAll(Bool abSilent = True)
	DPTController c = Ctrl()
	_runToken += 1
	Int hadGame = _activeGame
	_activeGame = -1
	_startingGame = False
	_activePunish = -1
	_startingPunish = False
	_punishRem = 0.0
	_punishPulseRem = 0.0
	_surfLastK = 0
	_surfHighWarned = False
	_wagerLastStillWorn = -1
	_publicFinishing = False
	_publicFinishStage = 0
	_publicFinishVibStarted = False
	_publicFinishRem = 0.0
	_publicFinishElapsed = 0.0

	c.ClearMinigameTimer()
	c.ClearPunishTimer()
	c.EndTrialObjective(0)
	c.IsPunishmentDenial = False
	c.IsPunishmentOverload = False
	c.IsPunishmentContraption = False

	c.StopModVibrations()
	BSSNative.ClearExternalStimulation("dpt_surf")
	BSSNative.ClearExternalStimulation("dpt_rgl")
	BSSNative.ClearExternalStimulation("dpt_overload")
	BSSNative.ClearExternalStimulation("dpt_public")
	BSSNative.SetDenialOverride(False)

	If c.PublicShowGlobal != None
		c.PublicShowGlobal.SetValue(0.0)
	EndIf
	c.GetDeviceMgr().RestoreEscapeWagerSwaps()
	c.GetExecutor().UpdatePublicTremorState()
	c.SyncGlobals()
	If !abSilent && hadGame >= 0
		Debug.Notification("Challenge cancelled.")
	EndIf
EndFunction

Function RollbackWagerDevices(Armor[] akDevices)
	DPTController c = Ctrl()
	Int i = 0
	While i < akDevices.Length
		If akDevices[i] != None
			c.GetDeviceMgr().UnlockSpecificAppliedDevice(akDevices[i])
		EndIf
		i += 1
	EndWhile
EndFunction

; --- Start Minigame: Starts DPTActiveTrialQuest objective (replaces noisy N/M notifications!) ---
Function StartMinigameByIndex(Int aiIndex, Bool abSkipStartSpeech = False, Int aiReservation = -1)
	DPTController c = Ctrl()
	If aiReservation >= 0 && (aiReservation != _runToken || !_startingGame)
		Return
	ElseIf aiReservation < 0 && _startingGame
		Return
	EndIf
	If _activeGame >= 0 || _activePunish >= 0 || _startingPunish || c.ContractDomRef == None
		_startingGame = False
		c.SyncGlobals()
		Return
	EndIf

	If c.HasOrgasmPermission
		_startingGame = False
		c.SyncGlobals()
		Debug.Notification("Finish your orgasm permission first.")
		Return
	EndIf

	; Each trial counts BSS_Orgasm or requires active resistance. Gate before gear changes.
	If !c.TrialMeterAvailable(True)
		_startingGame = False
		c.SyncGlobals()
		Return
	EndIf

	If aiIndex == 4 && !c.GetExecutor().IsInTownOrInn()
		_startingGame = False
		c.SyncGlobals()
		c.GetAnimAdapter().DomSpeak("public_show_out_of_town", "")
		Return
	EndIf

	; Lock immediately BEFORE any DD equip/wait calls so Director can NEVER propose a 2nd minigame mid-setup!
	_startingGame = True
	_runToken += 1
	Int myToken = _runToken
	Int myEpoch = c.SessionEpoch
	c.SyncGlobals()

	If aiIndex == 0
		Armor[] wager = new Armor[4]
		Int wagerRes = c.GetDeviceMgr().PrepareEscapeWager(wager, myEpoch)
		If myToken != _runToken || myEpoch != c.SessionEpoch || c.ContractDomRef == None
			_startingGame = False
			c.GetDeviceMgr().RestoreEscapeWagerSwaps()
			c.SyncGlobals()
			Return
		EndIf
		If wagerRes == -1
			_startingGame = False
			c.SyncGlobals()
			Debug.Notification("Cannot start Escape Wager: a worn restraint cannot be escaped.")
			Return
		ElseIf wagerRes == -3
			_startingGame = False
			c.SyncGlobals()
			Debug.Notification("Cannot start Escape Wager: you need lockpicks to escape a worn restraint.")
			Return
		ElseIf wagerRes <= 0
			_startingGame = False
			c.SyncGlobals()
			Debug.Notification("Cannot start Escape Wager: no eligible restraint available.")
			Return
		EndIf
		_wagerDevices = wager
		_wagerCount = wagerRes
		_wagerLastStillWorn = _wagerCount
	ElseIf aiIndex == 1 || aiIndex == 4
		c.GetDeviceMgr().EnsureOutdoorVibratingToys(myEpoch)
		If myToken != _runToken || myEpoch != c.SessionEpoch || c.ContractDomRef == None
			_startingGame = False
			c.SyncGlobals()
			Return
		EndIf
	Else
		EnsureVibratingToy(myEpoch)
		If myToken != _runToken || myEpoch != c.SessionEpoch || c.ContractDomRef == None
			_startingGame = False
			c.SyncGlobals()
			Return
		EndIf
	EndIf

	; The player may have changed the MCM setting while DD equipped a device.
	Bool available = c.TrialMeterAvailable(True)
	If myToken != _runToken || myEpoch != c.SessionEpoch
		Return
	EndIf
	If !available
		If aiIndex == 0
			c.GetDeviceMgr().RestoreEscapeWagerSwaps()
		EndIf
		ReleaseMinigameStart(myToken)
		Return
	EndIf
	_activeGame = aiIndex
	_startingGame = False
	_mgOrgasms = 0
	BSSNative.SetDenialOverride(False)
	c.SyncGlobals()
	String domName = c.GetDomName()

	If aiIndex == 0
		c.StartTrialObjective(10, 0, _wagerCount)
		If !abSkipStartSpeech
			c.GetAnimAdapter().DomSpeak("mg_escape_start", "", 2)
		EndIf
		If myToken != _runToken || myEpoch != c.SessionEpoch || _activeGame != 0
			Return
		EndIf
		Int escapeStrength = c.GetConfig().GetIniInt("Minigames", "iEscapeVibStrength", 3)
		Int escapeDuration = c.GetConfig().GetIniInt("Minigames", "iEscapeVibDurationSec", 25)
		c.RequestModVibration(escapeStrength, escapeDuration, True, False, myEpoch)
		c.SetMinigameTimer(3.0, True)

	ElseIf aiIndex == 1
		_enduranceDone = 0
		c.StartTrialObjective(20, 0, c.TravelEnduranceTarget)
		If !abSkipStartSpeech
			c.GetAnimAdapter().DomSpeak("mg_travel_start", "", 2)
		EndIf
		If myToken != _runToken || myEpoch != c.SessionEpoch || _activeGame != 1
			Return
		EndIf
		c.SetMinigameGameTimer(Utility.RandomFloat(c.TravelEnduranceIntervalMin as Float, c.TravelEnduranceIntervalMax as Float))

	ElseIf aiIndex == 2
		_surfWarmedUp = False
		_surfElapsed = 0.0
		_surfLowSec = 0.0
		_surfLastK = 0
		_surfHighWarned = False
		c.StartTrialObjective(30, 0, c.EdgeSurfDuration)
		If !abSkipStartSpeech
			c.GetAnimAdapter().DomSpeak("mg_surf_start", "", 2)
		EndIf
		If myToken != _runToken || myEpoch != c.SessionEpoch || _activeGame != 2
			Return
		EndIf
		c.SetMinigameTimer(2.0, True)

	ElseIf aiIndex == 3
		_rglRound = 0
		Int minRounds = c.GetConfig().GetIniInt("Minigames", "iRglRoundsMin", 3)
		Int maxRounds = c.GetConfig().GetIniInt("Minigames", "iRglRoundsMax", 4)
		If maxRounds < minRounds
			maxRounds = minRounds
		EndIf
		_rglTotalRounds = Utility.RandomInt(minRounds, maxRounds)
		_rglStartedFirstPhase = False
		_rglPrepRem = c.GetConfig().GetIniFloat("Minigames", "fRglPrepDelaySec", 3.5)
		_rglIsRed = False
		_rglPhaseRem = 0.0
		_rglGraceRem = 0.0
		_rglViolationSec = 0.0
		_rglGreenPenalties = 0
		_rglSneakDone = False
		c.StartTrialObjective(40, 0, _rglTotalRounds)
		If myToken != _runToken || myEpoch != c.SessionEpoch || _activeGame != 3
			Return
		EndIf
		; Give player the configured breathing room after closing briefing dialogue before first Red Light callout!
		c.SetMinigameTimer(1.0, True)

	ElseIf aiIndex == 4
		_publicVisited = new Actor[16]
		_publicCount = 0
		_publicFinishing = False
		_publicFinishStage = 0
		_publicFinishVibStarted = False
		_publicFinishRem = 0.0
		_publicFinishElapsed = 0.0
		If c.PublicShowGlobal != None
			c.PublicShowGlobal.SetValue(1.0)
		EndIf
		c.GetExecutor().UpdatePublicTremorState()
		If c.GetExecutor().IsInTownOrInn()
			BSSNative.SetExternalStimulation("dpt_public", c.GetConfig().GetIniFloat("Minigames", "fPublicTownAmbientStim", 1.1))
		EndIf
		c.StartTrialObjective(50, 0, c.PublicShowTargetCount)
		If !abSkipStartSpeech
			c.GetAnimAdapter().DomSpeak("mg_errand_start", "", 2)
		EndIf
		If myToken != _runToken || myEpoch != c.SessionEpoch || _activeGame != 4
			Return
		EndIf
		c.SetMinigameTimer(5.0, True)
	EndIf
EndFunction

Function EnsureVibratingToy(Int aiExpectedEpoch = -1)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	DPTDeviceManager dm = c.GetDeviceMgr()
	If libs == None
		Return
	EndIf
	Int myEpoch = aiExpectedEpoch
	If myEpoch < 0
		myEpoch = c.SessionEpoch
	EndIf
	If c.Strategy == 0
		dm.EquipTeaseToy(myEpoch)
		Return
	EndIf
	If dm.HasVibratingDevice()
		Return
	EndIf
	Keyword[] slots = new Keyword[4]
	slots[0] = libs.zad_DeviousPlugVaginal
	slots[1] = libs.zad_DeviousPlugAnal
	slots[2] = libs.zad_DeviousPiercingsVaginal
	slots[3] = libs.zad_DeviousPiercingsNipple
	Int i = 0
	While i < 4 && c.SessionEpoch == myEpoch
		If !PlayerRef.WornHasKeyword(slots[i])
			If dm.EquipKeywordDevice(slots[i], "soulgem", False, False, False, False, myEpoch)
				Armor eq = dm.GetWornDeviceAny(slots[i])
				If eq != None && dm.IsArmorVibratingToy(eq)
					Return
				EndIf
				If eq != None
					dm.UnlockSpecificAppliedDevice(eq)
				EndIf
			EndIf
		EndIf
		i += 1
	EndWhile
	; Final fallback: directly lock a guaranteed Soul Gem vibrating plug/piercing in any open unblocked slot
	Armor[] fallbacks = new Armor[4]
	fallbacks[0] = libs.plugSoulgemVag
	fallbacks[1] = libs.plugSoulgemAn
	fallbacks[2] = libs.piercingVSoul
	fallbacks[3] = libs.piercingNSoul
	i = 0
	While i < 4 && c.SessionEpoch == myEpoch
		If fallbacks[i] != None && !PlayerRef.WornHasKeyword(slots[i])
			Bool blocked = False
			If (i == 0 || i == 2) && dm.IsChannelBlockedByBelt(False)
				blocked = True
			ElseIf i == 1 && dm.IsChannelBlockedByBelt(True)
				blocked = True
			ElseIf i == 3 && dm.IsBreastBlockedByBra()
				blocked = True
			EndIf
			If !blocked
				Int src = 2
				If PlayerRef.GetItemCount(fallbacks[i]) > 0
					src = 0
				EndIf
				If libs.LockDevice(PlayerRef, fallbacks[i], False)
					Utility.Wait(0.15)
					If dm.IsDeviceActuallyWorn(fallbacks[i], slots[i])
						dm.RecordApplied(fallbacks[i], src, None)
						Return
					EndIf
				EndIf
			EndIf
		EndIf
		i += 1
	EndWhile
EndFunction

; Red/Green Light callout spoken via Force-Subtitle TACT proxy (Priority 2) + crisp vanilla audio chime (fixes #16)
Function BeginNextRGLPhase(Int aiExpectedEpoch, Int aiExpectedToken = -1)
	DPTController c = Ctrl()
	If c.SessionEpoch != aiExpectedEpoch || _activeGame != 3 || (aiExpectedToken >= 0 && aiExpectedToken != _runToken)
		Return
	EndIf
	Int myToken = _runToken
	_rglIsRed = !_rglIsRed
	; Generous 3.5s reaction grace window on every color switch so player can read & hear the cue cleanly
	DPTConfigLoader cfg = c.GetConfig()
	_rglGraceRem = cfg.GetIniFloat("Minigames", "fRglSwitchGraceSec", 3.5)
	_rglViolationSec = 0.0
	_rglSneakDone = False
	c.GetAnimAdapter().PlayRGLSignalChime(_rglIsRed)
	If _rglIsRed
		_rglPhaseRem = cfg.RandomIniFloat("Minigames", "fRglRedPhaseMinSec", 14.0, "fRglRedPhaseMaxSec", 20.0)
		c.GetAnimAdapter().DomSpeak("mg_rgl_red", "", 2)
	Else
		_rglRound += 1
		c.UpdateTrialObjective(_rglRound)
		_rglPhaseRem = cfg.RandomIniFloat("Minigames", "fRglGreenPhaseMinSec", 15.0, "fRglGreenPhaseMaxSec", 22.0)
		c.GetAnimAdapter().DomSpeak("mg_rgl_green", "", 2)
	EndIf
	If c.SessionEpoch != aiExpectedEpoch || _activeGame != 3 || myToken != _runToken
		Return
	EndIf
	BSSNative.SetExternalStimulation("dpt_rgl", cfg.GetIniFloat("Minigames", "fRglExternalStim", 2.0))
	If !c.IsModVibrationActiveOrPending()
		c.RequestModVibration(2, 20, True, True, aiExpectedEpoch)
	EndIf
EndFunction

; --- Public Show NPC Flirt Handler: rejects followers/teammates (#14) & holds final vibration before win! ---
Function OnPublicShowNpcFlirt(Actor akNpc)
	If _activeGame != 4 || _publicFinishing || akNpc == None || CancelIfMeterUnavailable()
		Return
	EndIf
	DPTController c = Ctrl()
	If akNpc == c.ContractDomRef || akNpc == PlayerRef || c.IsDomValidFollower(akNpc) || akNpc.IsPlayerTeammate()
		Return
	EndIf
	If !c.GetExecutor().IsInTownOrInn()
		c.GetAnimAdapter().DomSpeak("public_show_out_of_town", "")
		If c.PublicShowGlobal != None
			c.PublicShowGlobal.SetValue(0.0)
		EndIf
		Return
	EndIf

	Int i = 0
	While i < _publicCount
		If _publicVisited[i] == akNpc
			Debug.Notification("Public Show: already teased " + akNpc.GetDisplayName() + ".")
			Return
		EndIf
		i += 1
	EndWhile

	Int myToken = _runToken
	Int myEpoch = c.SessionEpoch

	If _publicCount < _publicVisited.Length
		_publicVisited[_publicCount] = akNpc
	EndIf
	_publicCount += 1

	DPTConfigLoader cfg = c.GetConfig()
	Int publicStrength = cfg.GetIniInt("Minigames", "iPublicNpcVibStrength", 5)
	Int publicDuration = cfg.GetIniInt("Minigames", "iPublicNpcVibDurationSec", 16)
	Bool isFinalNpc = (_publicCount >= c.PublicShowTargetCount)
	If isFinalNpc
		; Cover DD's 30s replacement wait, then hold for the requested duration.
		_publicFinishVibSeconds = publicDuration
		_publicFinishing = True
		_publicFinishStage = 1
		_publicFinishVibStarted = False
		_publicFinishRem = 32.0
		_publicFinishElapsed = 0.0
		If c.PublicShowGlobal != None
			c.PublicShowGlobal.SetValue(0.0)
		EndIf
	EndIf

	Bool vibStarted = c.RequestModVibration(publicStrength, publicDuration, True, False, myEpoch)
	BSSNative.AddOrgasmProgress(cfg.GetIniFloat("Minigames", "fPublicNpcMeterBurst", 9.0) * BSSNative.GetSensitivity() * 1.15)
	BSSNative.AddZoneSensitivity(0, cfg.GetIniFloat("Minigames", "fPublicNpcSensBonus", 0.04))
	c.GetExecutor().ApplyFlushedZone(0)
	c.GetAnimAdapter().PlayPlayerMoanOnly()

	; Fixes #06: If safeword cancelled OR orgasm already lost the challenge during PlayPlayerMoanOnly wait, abort!
	If myToken != _runToken || myEpoch != c.SessionEpoch || _activeGame != 4
		Return
	EndIf

	c.UpdateTrialObjective(_publicCount)
	If isFinalNpc
		c.GetAnimAdapter().DomSpeak("mg_errand_spike", "Hold steady through the final surge!", 2)
		If !vibStarted
			; Fallback if no vibrator was available -> 6s composure hold instead of instant close
			_publicFinishStage = 2
			_publicFinishRem = 6.0
		EndIf
		c.SetMinigameTimer(2.0, True)
	Else
		c.GetAnimAdapter().DomSpeak("mg_errand_spike", "", 0)
	EndIf
EndFunction

; Invalidate the run before cross-script cleanup. Leave the session, punishments
; and reward channels alone. Late callbacks fail the existing run-token guards.
Bool Function CancelIfMeterUnavailable()
	Int token = _runToken
	If _activeGame < 0
		Return False
	EndIf
	Bool available = Ctrl().TrialMeterAvailable()
	If _activeGame < 0 || token != _runToken
		Return True
	EndIf
	If available
		Return False
	EndIf
	_runToken += 1
	_activeGame = -1
	CancelMeterTrial(token)
	Return True
EndFunction

Function CancelMeterTrial(Int oldToken)
	_startingGame = True
	DPTController c = Ctrl()
	c.GetDirector().DiscardTrialChecks(oldToken)
	c.EndTrialObjective(0)
	StopActiveMinigame(True)
	ReleaseMinigameStart(oldToken + 1)
	Debug.Notification("Challenge cancelled without penalty. Check Devious Mechanics 1.1.1 and its Orgasm System.")
EndFunction

Function StopActiveMinigame(Bool abSilent = False)
	DPTController c = Ctrl()
	Int prev = _activeGame
	_activeGame = -1
	_surfLastK = 0
	_surfHighWarned = False
	_wagerLastStillWorn = -1
	_publicFinishing = False
	_publicFinishStage = 0
	_publicFinishVibStarted = False
	_publicFinishRem = 0.0
	_publicFinishElapsed = 0.0
	c.ClearMinigameTimer()
	c.StopModVibrations()
	BSSNative.ClearExternalStimulation("dpt_surf")
	BSSNative.ClearExternalStimulation("dpt_rgl")
	BSSNative.ClearExternalStimulation("dpt_public")
	If c.PublicShowGlobal != None
		c.PublicShowGlobal.SetValue(0.0)
	EndIf
	c.GetDeviceMgr().RestoreEscapeWagerSwaps()
	c.GetExecutor().UpdatePublicTremorState()
	c.SyncGlobals()
	If !abSilent && prev >= 0
		Debug.Notification("Challenge stopped.")
	EndIf
EndFunction

; --- Atomic Single-Settlement (locks _activeGame=-1 & advances _runToken BEFORE any cross-script call!) ---
Function FinishMinigame(Bool abWon, Int aiExpectedToken = -1)
	SettleMinigame(abWon, aiExpectedToken, -1, -1)
EndFunction

Bool Function SettleMinigame(Bool abWon, Int aiExpectedToken, Int aiExpectedEpoch, Int aiExpectedTamperToken)
	If _activeGame < 0 || (aiExpectedToken >= 0 && aiExpectedToken != _runToken)
		Return False
	EndIf
	_runToken += 1
	_activeGame = -1
	_publicFinishing = False
	_publicFinishStage = 0
	_publicFinishVibStarted = False

	Int claimed = _runToken
	DPTController c = Ctrl()
	Bool available = c.TrialMeterAvailable()
	If claimed != _runToken
		Return False
	EndIf
	If !available
		CancelMeterTrial(claimed - 1)
		Return True
	EndIf
	DPTDirector director = c.GetDirector()
	If aiExpectedTamperToken >= 0
		director.RegisterMinigameTamper()
		c.AdjustMood(1)
	EndIf
	If abWon
		c.EndTrialObjective(1)
	Else
		c.EndTrialObjective(2)
	EndIf
	StopActiveMinigame(True)
	c.GetDeviceMgr().RestoreEscapeWagerSwaps()

	If aiExpectedTamperToken >= 0 && !director.IsTamperExecutionCurrent(aiExpectedEpoch, aiExpectedTamperToken)
		Return True
	EndIf
	If abWon
		c.AdjustMood(-1)
	Else
		c.AdjustMood(1)
	EndIf
	If aiExpectedTamperToken >= 0
		c.GetAnimAdapter().DomSpeakWithTamperGuard("tamper_mg_fail", c.GetDomName() + " catches you removing gear during the trial!", 2, aiExpectedEpoch, aiExpectedTamperToken)
		If !director.IsTamperExecutionCurrent(aiExpectedEpoch, aiExpectedTamperToken)
			Return True
		EndIf
	EndIf
	director.OnMinigameCompleted(abWon)
	Return True
EndFunction

Function OnPlayerOrgasm()
	If _activePunish == 1
		_overloadOrgasms += 1
		DPTController c = Ctrl()
		c.UpdateTrialObjective(_overloadOrgasms)
		If _overloadOrgasms >= c.OverloadTargetOrgasms
			EndActivePunishment()
		EndIf
		Return
	EndIf

	If _activeGame < 0
		Return
	EndIf
	Int myToken = _runToken
	DPTController c2 = Ctrl()
	_mgOrgasms += 1
	If _activeGame == 0
		If _mgOrgasms >= c2.EscapeMaxOrgasms
			FinishMinigame(False, myToken)
		EndIf
	ElseIf _activeGame == 1
		If _mgOrgasms >= c2.TravelEnduranceMaxOrgasms
			FinishMinigame(False, myToken)
		EndIf
	Else
		FinishMinigame(False, myToken)
	EndIf
EndFunction

; --- Start 1 of 3 Punishments: Starts Punishment Quest Objective & skips duplicate speech when coming from Ritual Dialogue ---
Function StartPunishment(Int aiType, Bool abFromRitual = False)
	DPTController c = Ctrl()
	If _activePunish >= 0 || c.ContractDomRef == None
		_startingPunish = False
		c.SyncGlobals()
		Return
	EndIf
	If c.HasOrgasmPermission
		_startingPunish = False
		c.SyncGlobals()
		Return
	EndIf

	_startingPunish = True
	_runToken += 1
	Int myToken = _runToken
	Int myEpoch = c.SessionEpoch
	c.SyncGlobals()

	If aiType == 2
		If !c.AllowContraption || !c.GetDeviceMgr().LockIntoSafeContraption(True)
			If myToken != _runToken || myEpoch != c.SessionEpoch
				_startingPunish = False
				c.GetDeviceMgr().ReleaseContraption(True)
				c.SyncGlobals()
				Return
			EndIf
			aiType = Utility.RandomInt(0, 1)
		ElseIf myToken != _runToken || myEpoch != c.SessionEpoch
			_startingPunish = False
			c.GetDeviceMgr().ReleaseContraption(True)
			c.SyncGlobals()
			Return
		EndIf
	EndIf

	String domName = c.GetDomName()

	If aiType == 0
		Bool swappedDenial = c.GetDeviceMgr().ApplyBlackSoulGemDenialPlug()
		If myToken != _runToken || myEpoch != c.SessionEpoch
			_startingPunish = False
			c.GetDeviceMgr().RestorePunishmentSwaps()
			c.SyncGlobals()
			Return
		EndIf
		_activePunish = 0
		_startingPunish = False
		c.IsPunishmentDenial = True
		c.SyncGlobals()
		Float denialDuration = c.GetConfig().GetIniFloat("Punishments", "fDenialDurationSec", 30.0)
		Int denialSeconds = Math.Ceiling(denialDuration)
		c.StartTrialObjective(60, 0, denialSeconds)
		String dNotice = domName + " starts denial punishment."
		If swappedDenial
			dNotice = domName + " locks a Black Soul Gem plug inside you."
		EndIf
		If !abFromRitual
			c.GetAnimAdapter().DomSpeak("punish_denial_blacksoul", dNotice, 2)
		EndIf
		c.GetAnimAdapter().PlayPlayerMoanOnly()
		; Fixes #04: Abort BEFORE locking core DenialOverride or timer if OOC cancelled during moan wait!
		If myToken != _runToken || myEpoch != c.SessionEpoch || _activePunish != 0
			c.EndTrialObjective(0)
			c.GetDeviceMgr().RestorePunishmentSwaps()
			Return
		EndIf
		BSSNative.SetDenialOverride(True)
		If swappedDenial || c.GetDeviceMgr().HasVibratingDevice()
			c.RequestModVibration(5, denialSeconds, True, False, myEpoch)
		Else
			BSSNative.SetExternalStimulation("dpt_overload", c.GetConfig().GetIniFloat("Punishments", "fDenialFallbackStim", 4.5))
		EndIf
		_punishRem = denialDuration
		_punishPulseRem = 6.0
		c.SetPunishTimer(4.0, True)

	ElseIf aiType == 1
		Bool swappedOverload = c.GetDeviceMgr().ApplyForcedOverloadToys()
		If myToken != _runToken || myEpoch != c.SessionEpoch
			_startingPunish = False
			c.GetDeviceMgr().RestorePunishmentSwaps()
			c.SyncGlobals()
			Return
		EndIf
		_activePunish = 1
		_startingPunish = False
		c.IsPunishmentOverload = True
		_overloadOrgasms = 0
		c.SyncGlobals()
		c.StartTrialObjective(70, 0, c.OverloadTargetOrgasms)
		String oNotice = domName + " triggers forced overload."
		If swappedOverload
			oNotice = domName + " swaps in Soul Gem overload toys."
		EndIf
		If !abFromRitual
			c.GetAnimAdapter().DomSpeak("punish_overload_equip", oNotice, 2)
		EndIf
		c.GetAnimAdapter().PlayPlayerMoanOnly()
		; Fixes #04: Abort BEFORE writing dpt_overload stimulation or timer if OOC cancelled during moan wait!
		If myToken != _runToken || myEpoch != c.SessionEpoch || _activePunish != 1
			c.EndTrialObjective(0)
			c.GetDeviceMgr().RestorePunishmentSwaps()
			Return
		EndIf
		BSSNative.SetDenialOverride(False)
		DPTConfigLoader overloadCfg = c.GetConfig()
		BSSNative.SetExternalStimulation("dpt_overload", overloadCfg.GetIniFloat("Punishments", "fOverloadExternalStim", 7.5))
		If swappedOverload || c.GetDeviceMgr().HasVibratingDevice()
			c.RequestModVibration(overloadCfg.GetIniInt("Punishments", "iOverloadVibStrength", 5), 30, True, False, myEpoch)
		EndIf
		_punishRem = overloadCfg.GetIniFloat("Punishments", "fOverloadSafetyTimeoutSec", 180.0)
		_punishPulseRem = 10.0
		c.SetPunishTimer(4.0, True)

	ElseIf aiType == 2
		_activePunish = 2
		_startingPunish = False
		c.IsPunishmentContraption = True
		c.SyncGlobals()
		c.StartTrialObjective(80, 0, c.ContraptionDuration)
		String cNotice = domName + " seals you into a contraption."
		If !abFromRitual
			c.GetAnimAdapter().DomSpeak("punish_contraption_seal", cNotice, 2)
		EndIf
		c.GetAnimAdapter().PlayPlayerMoanOnly()
		If myToken != _runToken || myEpoch != c.SessionEpoch || _activePunish != 2
			c.EndTrialObjective(0)
			c.GetDeviceMgr().ReleaseContraption(True)
			Return
		EndIf
		_punishRem = c.ContraptionDuration as Float
		_punishPulseRem = 35.0
		c.SetPunishTimer(5.0, True)
	Else
		_startingPunish = False
	EndIf
	c.SyncGlobals()
EndFunction

Function EndActivePunishment()
	If _activePunish < 0
		Return
	EndIf
	DPTController c = Ctrl()
	Int finished = _activePunish
	_activePunish = -1
	_punishRem = 0.0
	_punishPulseRem = 0.0
	c.ClearPunishTimer()
	c.EndTrialObjective(1)

	c.StopModVibrations()
	BSSNative.ClearExternalStimulation("dpt_overload")
	BSSNative.SetDenialOverride(False)

	If finished == 0
		c.IsPunishmentDenial = False
		c.GetDeviceMgr().RestoreDenialPlug()
	ElseIf finished == 1
		c.IsPunishmentOverload = False
		c.GetDeviceMgr().RestoreOverloadToys()
		c.GetExecutor().ApplyBreathless()
	ElseIf finished == 2
		c.IsPunishmentContraption = False
		c.GetDeviceMgr().ReleaseContraption(True)
	EndIf

	c.SyncGlobals()
	c.GetAnimAdapter().DomSpeak("punish_end", "")
	c.GetDirector().OnPunishmentFinished()
EndFunction

Function TickPunishment(Float afElapsed)
	If _activePunish < 0
		Return
	EndIf
	DPTController c = Ctrl()
	Int myToken = _runToken
	Int myEpoch = c.SessionEpoch

	If PlayerRef.IsInCombat()
		c.SetPunishTimer(4.0)
		Return
	EndIf
	_punishRem -= afElapsed
	_punishPulseRem -= afElapsed
	If _punishRem <= 0.0
		EndActivePunishment()
		Return
	EndIf
	If _punishPulseRem <= 0.0
		If _activePunish == 0
			If !c.IsModVibrationActiveOrPending()
				c.RequestModVibration(5, 12, True, True, myEpoch)
			EndIf
			_punishPulseRem = 6.0
		ElseIf _activePunish == 1
			If !c.IsModVibrationActiveOrPending()
				DPTConfigLoader overloadCfg = c.GetConfig()
				Int pulseStrength = overloadCfg.GetIniInt("Punishments", "iOverloadVibStrength", 5)
				Int pulseDuration = overloadCfg.GetIniInt("Punishments", "iOverloadVibDurationSec", 16)
				c.RequestModVibration(pulseStrength, pulseDuration, True, True, myEpoch)
			EndIf
			_punishPulseRem = 10.0
		ElseIf _activePunish == 2
			c.GetExecutor().ExecuteDDAction("vibrate_high", True)
			_punishPulseRem = c.GetConfig().GetIniFloat("Punishments", "fContraptionVibIntervalSec", 40.0)
		EndIf
	EndIf
	If myToken == _runToken && myEpoch == c.SessionEpoch && _activePunish >= 0
		c.SetPunishTimer(4.0)
	EndIf
EndFunction

Function TickMinigame(Float afElapsed)
	If _activeGame < 0 || CancelIfMeterUnavailable()
		Return
	EndIf
	DPTController c = Ctrl()
	Int myToken = _runToken
	Int myEpoch = c.SessionEpoch

	If _activeGame == 0
		Int stillWorn = 0
		Int i = 0
		While i < _wagerDevices.Length
			If _wagerDevices[i] != None && c.GetDeviceMgr().IsDeviceActuallyWorn(_wagerDevices[i])
				stillWorn += 1
			EndIf
			i += 1
		EndWhile
		If stillWorn == 0
			FinishMinigame(True, myToken)
			Return
		EndIf
		If _wagerLastStillWorn >= 0 && stillWorn < _wagerLastStillWorn
			_wagerLastStillWorn = stillWorn
			c.UpdateTrialObjective(_wagerCount - stillWorn)
		EndIf
		If !c.IsModVibrationActiveOrPending()
			Int escapeStrength = c.GetConfig().GetIniInt("Minigames", "iEscapeVibStrength", 3)
			c.RequestModVibration(escapeStrength, 20, True, True, myEpoch)
		EndIf
		If myToken == _runToken && myEpoch == c.SessionEpoch && _activeGame == 0
			c.SetMinigameTimer(3.0)
		EndIf

	ElseIf _activeGame == 1
		If PlayerRef.IsInCombat() || PlayerRef.IsSneaking() || Utility.IsInMenuMode()
			c.SetMinigameTimer(15.0)
			Return
		EndIf
		_enduranceDone += 1
		Int r = Utility.RandomInt(0, 2)
		If r == 0
			c.GetExecutor().ExecuteDDAction("vibrate_high", False)
		ElseIf r == 1
			c.GetExecutor().ExecuteDDAction("inflate", False)
		Else
			c.GetExecutor().ExecuteDirectAction("verbal_tease", False)
		EndIf
		If myToken != _runToken || myEpoch != c.SessionEpoch || _activeGame != 1
			Return
		EndIf
		c.UpdateTrialObjective(_enduranceDone)
		If _enduranceDone >= c.TravelEnduranceTarget
			FinishMinigame(True, myToken)
			Return
		EndIf
		c.SetMinigameGameTimer(Utility.RandomFloat(c.TravelEnduranceIntervalMin as Float, c.TravelEnduranceIntervalMax as Float))

	ElseIf _activeGame == 2
		DPTConfigLoader surfCfg = c.GetConfig()
		Float minMeter = surfCfg.GetIniFloat("Minigames", "fEdgeSurfMinMeter", 65.0)
		Float maxMeter = surfCfg.GetIniFloat("Minigames", "fEdgeSurfMaxMeter", 95.0)
		If maxMeter < minMeter
			maxMeter = minMeter
		EndIf
		Float meter = BSSNative.GetOrgasmMeter()
		If meter > maxMeter
			BSSNative.ClearExternalStimulation("dpt_surf")
			c.StopModVibrations()
			_surfLastK = 0
			If !_surfHighWarned
				_surfHighWarned = True
				c.GetAnimAdapter().DomSpeak("mg_surf_too_high", "")
			EndIf
		ElseIf meter > maxMeter - 3.0
			BSSNative.ClearExternalStimulation("dpt_surf")
		Else
			_surfHighWarned = False
			Float rEff = BSSNative.GetResistReductionPerSecond()
			If rEff < 1.5
				rEff = 1.5
			EndIf
			Float gTarget = surfCfg.GetIniFloat("Minigames", "fEdgeSurfTargetResistRatio", 0.72) * rEff
			Float bestRate = 0.0
			Float bestDiff = 9999.0
			Int bestK = 0
			Int k = 1
			While k <= 5
				Float rate = BSSNative.GetVibrationGainPerSecond(k)
				If rate > 0.01 && rate <= 0.85 * rEff
					Float diff = Math.Abs(gTarget - rate)
					If diff < bestDiff
						bestK = k
						bestRate = rate
						bestDiff = diff
					EndIf
				EndIf
				k += 1
			EndWhile
			If myToken != _runToken || myEpoch != c.SessionEpoch || _activeGame != 2 || CancelIfMeterUnavailable()
				Return
			EndIf
			If bestK > 0
				If !c.IsModVibrationActiveOrPending() || _surfLastK != bestK
					c.StopModVibrations()
					If c.RequestModVibration(bestK, 8, True, True, myEpoch)
						_surfLastK = bestK
					Else
						_surfLastK = 0
						bestRate = 0.0
					EndIf
				EndIf
			ElseIf _surfLastK > 0
				c.StopModVibrations()
				_surfLastK = 0
			EndIf
			If myToken != _runToken || myEpoch != c.SessionEpoch || _activeGame != 2
				Return
			EndIf
			Float gap = gTarget - bestRate
			If gap < 0.0
				gap = 0.0
			EndIf
			BSSNative.SetExternalStimulation("dpt_surf", gap)
		EndIf

		If !_surfWarmedUp
			If meter >= minMeter
				_surfWarmedUp = True
				c.GetAnimAdapter().DomSpeak("mg_surf_zone_reached", "")
			EndIf
		Else
			If meter < minMeter
				Float prevLow = _surfLowSec
				_surfLowSec += afElapsed
				Float lowFail = surfCfg.GetIniFloat("Minigames", "fEdgeSurfLowFailSec", 8.0)
				Float warnAt = lowFail * 0.5
				If warnAt > 4.0
					warnAt = 4.0
				EndIf
				If prevLow < warnAt && _surfLowSec >= warnAt
					c.GetAnimAdapter().DomSpeak("mg_surf_low_warn", "")
				EndIf
				If _surfLowSec >= lowFail
					FinishMinigame(False, myToken)
					Return
				EndIf
			ElseIf meter <= maxMeter
				_surfElapsed += afElapsed
				Int surfBucket = ((_surfElapsed as Int) / 10) * 10
				If surfBucket > 0 && surfBucket <= c.EdgeSurfDuration
					c.UpdateTrialObjective(surfBucket)
				EndIf
				If _surfElapsed >= (c.EdgeSurfDuration as Float)
					c.UpdateTrialObjective(c.EdgeSurfDuration)
					FinishMinigame(True, myToken)
					Return
				EndIf
			EndIf
		EndIf
		If myToken == _runToken && myEpoch == c.SessionEpoch && _activeGame == 2
			c.SetMinigameTimer(2.0)
		EndIf

	ElseIf _activeGame == 3
		If !_rglStartedFirstPhase
			_rglPrepRem -= afElapsed
			If _rglPrepRem <= 0.0
				_rglStartedFirstPhase = True
				BeginNextRGLPhase(myEpoch, myToken)
			EndIf
			If myToken == _runToken && myEpoch == c.SessionEpoch && _activeGame == 3
				c.SetMinigameTimer(1.0)
			EndIf
			Return
		EndIf
		; Fixes #23: Subtract only the time genuinely past the 3.5-second grace boundary!
		Float violDt = afElapsed
		If _rglGraceRem > 0.0
			If afElapsed <= _rglGraceRem
				_rglGraceRem -= afElapsed
				violDt = 0.0
			Else
				violDt = afElapsed - _rglGraceRem
				_rglGraceRem = 0.0
			EndIf
		EndIf
		_rglPhaseRem -= afElapsed
		If _rglPhaseRem <= 0.0
			If !_rglIsRed && _rglRound >= _rglTotalRounds
				FinishMinigame(True, myToken)
				Return
			EndIf
			BeginNextRGLPhase(myEpoch, myToken)
		ElseIf violDt > 0.0
			Bool res = BSSNative.IsResisting()
			If _rglIsRed
				If !res
					_rglViolationSec += violDt
					If _rglViolationSec >= c.GetConfig().GetIniFloat("Minigames", "fRglRedFailSec", 5.5)
						FinishMinigame(False, myToken)
						Return
					EndIf
				ElseIf !_rglSneakDone && _rglPhaseRem <= 7.0
					_rglSneakDone = True
					If Utility.RandomInt(1, 100) <= c.GetConfig().GetIniInt("Minigames", "iRglSneakPulseChance", 45)
						c.GetExecutor().ExecuteSneakInflateOrPulse(myEpoch)
					EndIf
				EndIf
			Else
				If res
					_rglViolationSec += violDt
					If _rglViolationSec >= c.GetConfig().GetIniFloat("Minigames", "fRglGreenPenaltySec", 3.0)
						_rglViolationSec = 0.0
						_rglGreenPenalties += 1
						_rglPhaseRem += 4.0
						BSSNative.AddOrgasmProgress(5.0 * BSSNative.GetSensitivity())
						c.GetAnimAdapter().DomSpeak("mg_rgl_green_penalty", "", 2)
						If _rglGreenPenalties >= c.GetConfig().GetIniInt("Minigames", "iRglMaxGreenPenalties", 3)
							FinishMinigame(False, myToken)
							Return
						EndIf
					EndIf
				EndIf
			EndIf
		EndIf
		If myToken == _runToken && myEpoch == c.SessionEpoch && _activeGame == 3
			c.SetMinigameTimer(1.0)
		EndIf

	ElseIf _activeGame == 4
		; Always maintain town/inn & dpt_public state FIRST (even during final vibration hold!)
		Bool inTown = c.GetExecutor().IsInTownOrInn()
		If c.PublicShowGlobal != None
			If inTown && !_publicFinishing
				c.PublicShowGlobal.SetValue(1.0)
			Else
				c.PublicShowGlobal.SetValue(0.0)
			EndIf
		EndIf
		If inTown
			BSSNative.SetExternalStimulation("dpt_public", c.GetConfig().GetIniFloat("Minigames", "fPublicTownAmbientStim", 1.1))
		Else
			BSSNative.ClearExternalStimulation("dpt_public")
		EndIf
		c.GetExecutor().UpdatePublicTremorState()

		If _publicFinishing
			_publicFinishElapsed += afElapsed
			_publicFinishRem -= afElapsed
			If _publicFinishStage == 1
				; Waiting for final vibration to actually start (up to 32s covering DD's 30s stop-old wait)
				If _publicFinishRem <= 0.0 || !c.IsModVibrationActiveOrPending()
					_publicFinishStage = 2
					_publicFinishRem = 6.0
				EndIf
			Else
				If _publicFinishRem <= 0.0 || (_publicFinishVibStarted && !c.IsModVibrationActiveOrPending())
					FinishMinigame(True, myToken)
					Return
				EndIf
			EndIf
			If myToken == _runToken && myEpoch == c.SessionEpoch && _activeGame == 4
				c.SetMinigameTimer(2.0)
			EndIf
			Return
		EndIf

		If myToken == _runToken && myEpoch == c.SessionEpoch && _activeGame == 4
			c.SetMinigameTimer(5.0)
		EndIf
	EndIf
EndFunction
