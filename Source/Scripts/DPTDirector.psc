Scriptname DPTDirector extends Quest

Actor Property PlayerRef Auto

; 5-Phase Dedicated State Machine: 0=Setup, 1=Tease, 2=Escalate, 3=Minigame, 4=Resolution
Int _phase = 0
Int _teaseSteps = 0
Int _escalationMilestone = 0
Float _releaseUrge = 0.0
Int _roundOrgasms = 0
Int _roundMinigames = 0
Int _roundPunishments = 0
Bool _promptingContinue = False

; Unified Blocking Ritual Dialogue state (0=None, 1=Punishment, 2=Minigame, 3=Reward)
Bool _ritualWaiting = False
Int _pendingRitualKind = 0
Int _pendingRitualSubtype = 0
Int _pendingRitualReason = 0
Int _ritualToken = 0
; 0 idle, 1 preparing, 2 DD pulse, 3 timed fallback, 4 full scene, 5 settling
Int _rewardPhase = 0
Int _rewardSerial = 0
Int _rewardEpoch = -1
Bool _rewardSucceeded = False
Bool _rewardRetried = False
Float _rewardRemaining = 0.0

; Countdown cooldowns (fixes #09)
Float _resistTauntRem = 0.0
Float _edgeTauntRem = 0.0
Bool _running = False

; Anti-tampering session count, execution token, and eight-entry FIFO.
Int _sessionTamperCount = 0
Int _tamperExecToken = 0
Bool _handlingTamper = False
Armor[] _tamperQDev
Keyword[] _tamperQKw
Int[] _tamperQEpoch
Int[] _tamperQRun
Int _tamperQHead = 0
Int _tamperQCount = 0

DPTController Function Ctrl()
	Return (Self as Quest) as DPTController
EndFunction

Bool Function IsRunning()
	Return _running
EndFunction

Bool Function IsPromptingContinue()
	Return _promptingContinue
EndFunction

Int Function GetPendingRitualKind()
	Return _pendingRitualKind
EndFunction

Int Function GetPendingRitualSubtype()
	Return _pendingRitualSubtype
EndFunction

Int Function GetPendingRitualReason()
	Return _pendingRitualReason
EndFunction

Bool Function IsAnyRitualOrContinuePending()
	If _rewardPhase != 0 || _promptingContinue || _ritualWaiting
		Return True
	EndIf
	If _pendingRitualKind == 2 && (_pendingRitualReason == 1 || _pendingRitualReason == 2)
		; Player-initiated briefing (Dialogue or Wheel) only blocks while the dialogue menu is actually open
		Return UI.IsMenuOpen("Dialogue Menu")
	EndIf
	Return _pendingRitualKind > 0
EndFunction

; Called by Begin Fragment when player proposes a minigame via native dialogue -> enters shared briefing/repeat loop!
Function PreparePlayerMinigameBriefing(Int aiMgId)
	DPTController c = Ctrl()
	If c.ContractDomRef == None || c.GetMinigameMgr().IsActive() || c.GetMinigameMgr().IsPunishmentRunning() || _promptingContinue || _ritualWaiting
		Return
	EndIf
	If _pendingRitualKind > 0 && !(_pendingRitualKind == 2 && (_pendingRitualReason == 1 || _pendingRitualReason == 2))
		Return
	EndIf
	_ritualToken += 1
	_pendingRitualKind = 2
	_pendingRitualSubtype = aiMgId
	_pendingRitualReason = 1
	c.SyncGlobals()
EndFunction

; Called by Hotkey Wheel (Insert -> Challenge) -> opens the exact same native rule-briefing/repeat dialogue loop!
Bool Function LaunchWheelMinigameBriefing(Int aiMgId)
	DPTController c = Ctrl()
	If !c.TrialMeterAvailable(True)
		Return False
	EndIf
	If RejectMinigameForPendingTamper()
		Return False
	EndIf
	If c.ContractDomRef == None || c.GetMinigameMgr().IsActive() || c.GetMinigameMgr().IsPunishmentRunning() || IsAnyRitualOrContinuePending()
		Return False
	EndIf
	If c.HasOrgasmPermission
		Debug.Notification("Finish your orgasm permission first.")
		Return False
	EndIf
	If aiMgId == 4 && !c.GetExecutor().IsInTownOrInn()
		c.GetAnimAdapter().DomSpeak("public_show_out_of_town", "")
		Return False
	EndIf
	If aiMgId == 0
		Int escElig = c.GetDeviceMgr().CheckEscapeWagerEligibility()
		If escElig == -1
			Debug.Notification("Cannot start Escape Wager: a worn restraint cannot be escaped.")
			Return False
		ElseIf escElig == -3
			Debug.Notification("Cannot start Escape Wager: you need lockpicks to escape a worn restraint.")
			Return False
		ElseIf escElig != 0
			Debug.Notification("Cannot start Escape Wager: no eligible restraint available.")
			Return False
		EndIf
	EndIf
	If c.IsDomNearbyForDirector() && !PlayerRef.IsInCombat()
		Int ritRes = LaunchBlockingRitual(2, aiMgId, 2, False, False)
		If ritRes == 1
			Return True
		ElseIf ritRes == -1
			; Cancelled/invalidated mid-wait (e.g. Safeword) -> abort cleanly instead of starting remotely!
			Return False
		EndIf
	EndIf
	; Fallback when Dom is far away or in combat (e.g. Travel Loop): start directly with cooldown check
	Return c.GetMenuMgr().StartProposedMinigame(aiMgId, True)
EndFunction

Function ClearAllPendingRituals()
	_ritualToken += 1
	_ritualWaiting = False
	_pendingRitualKind = 0
	_pendingRitualSubtype = 0
	_pendingRitualReason = 0
	_promptingContinue = False
EndFunction

Function TickCooldowns(Float afDt)
	If _rewardRemaining > 0.0
		_rewardRemaining -= afDt
	EndIf
	If _resistTauntRem > 0.0
		_resistTauntRem -= afDt
		If _resistTauntRem < 0.0
			_resistTauntRem = 0.0
		EndIf
	EndIf
	If _edgeTauntRem > 0.0
		_edgeTauntRem -= afDt
		If _edgeTauntRem < 0.0
			_edgeTauntRem = 0.0
		EndIf
	EndIf
EndFunction

Function EnsureTamperQueue()
	If _tamperQDev.Length != 8
		_tamperQDev = new Armor[8]
	EndIf
	If _tamperQKw.Length != 8
		_tamperQKw = new Keyword[8]
	EndIf
	If _tamperQEpoch.Length != 8
		_tamperQEpoch = new Int[8]
	EndIf
	If _tamperQRun.Length != 8
		_tamperQRun = new Int[8]
	EndIf
EndFunction

Function DropTamperQueueEntries(Int aiCount)
	While aiCount > 0 && _tamperQCount > 0
		_tamperQDev[_tamperQHead] = None
		_tamperQKw[_tamperQHead] = None
		_tamperQEpoch[_tamperQHead] = 0
		_tamperQRun[_tamperQHead] = -1
		_tamperQHead = (_tamperQHead + 1) % 8
		_tamperQCount -= 1
		aiCount -= 1
	EndWhile
EndFunction

; A cancelled trial cannot turn its queued checks into post-trial offenses.
Function DiscardTrialChecks(Int run)
	Int i = 0
	While i < _tamperQCount
		Int entry = (_tamperQHead + i) % 8
		If _tamperQRun[entry] == run
			_tamperQDev[entry] = None
		EndIf
		i += 1
	EndWhile
EndFunction

Function ClearTamperQueue()
	EnsureTamperQueue()
	DropTamperQueueEntries(_tamperQCount)
	_tamperQHead = 0
EndFunction

Function InvalidateTamperExecution()
	_tamperExecToken += 1
	_handlingTamper = False
	ClearTamperQueue()
	Ctrl().ClearTamperTimer()
EndFunction

Bool Function IsTamperExecutionCurrent(Int aiExpectedEpoch, Int aiExpectedTamperToken)
	DPTController c = Ctrl()
	Return c.SessionEpoch == aiExpectedEpoch && c.SessionMode != 0 && _running && c.ContractDomRef != None && _tamperExecToken == aiExpectedTamperToken
EndFunction

Bool Function HasPendingUnwornTamper()
	DPTController c = Ctrl()
	DPTDeviceManager devices = c.GetDeviceMgr()
	Int epoch = c.SessionEpoch
	Int i = 0
	While i < _tamperQCount
		Int entry = (_tamperQHead + i) % 8
		Armor dev = _tamperQDev[entry]
		If dev != None && _tamperQEpoch[entry] == epoch && !devices.IsDeviceActuallyWorn(dev, _tamperQKw[entry])
			Return True
		EndIf
		i += 1
	EndWhile
	Return False
EndFunction

Bool Function RejectMinigameForPendingTamper()
	If !HasPendingUnwornTamper()
		Return False
	EndIf
	Ctrl().SetTamperRetryTimer(0.2)
	Return True
EndFunction

Function ResetEphemeralCooldowns()
	DPTController c = Ctrl()
	_resistTauntRem = 0.0
	_edgeTauntRem = 0.0
	InvalidateTamperExecution()
	; Always invalidate stale pre-reload async waits/tokens, but PRESERVE already-published Punishment/Reward/Continue dialogues!
	_ritualToken += 1
	_ritualWaiting = False
	If c.ContractDomRef == None
		ClearAllPendingRituals()
	Else
		; Player-initiated minigame briefings (Dialogue/Wheel) do not survive load -> clear only those
		If _pendingRitualKind == 2 && (_pendingRitualReason == 1 || _pendingRitualReason == 2)
			_pendingRitualKind = 0
			_pendingRitualSubtype = 0
			_pendingRitualReason = 0
		EndIf
		If _pendingRitualKind == 2 && _pendingRitualReason == 0 && (c.SessionMode != 2 || !_running)
			_pendingRitualKind = 0
			_pendingRitualSubtype = 0
			_pendingRitualReason = 0
		EndIf
		If _promptingContinue && (c.SessionMode != 2 || !_running)
			_promptingContinue = False
		EndIf
	EndIf
	c.SyncGlobals()
	If c.ContractDomRef != None && (_pendingRitualKind > 0 || _promptingContinue)
		Debug.Notification(c.GetDomName() + " still wants a word with you - speak to them when ready.")
	EndIf
EndFunction

Function ResetTamperCount()
	_sessionTamperCount = 0
	InvalidateTamperExecution()
EndFunction

; Checks DDNG's 5 SexLab Animation Filter temporary-strip StorageUtil keys so SexLab auto-unequip NEVER triggers anti-tampering!
Bool Function IsDDTempStripActive()
	If PlayerRef == None
		Return False
	EndIf
	If StorageUtil.GetFormValue(PlayerRef, "zadStoredBondage", None) != None
		Return True
	EndIf
	If StorageUtil.GetFormValue(PlayerRef, "zadstoredBelt", None) != None
		Return True
	EndIf
	If StorageUtil.GetFormValue(PlayerRef, "zadstoredGag", None) != None
		Return True
	EndIf
	If StorageUtil.GetFormValue(PlayerRef, "zadstoredPlugV", None) != None
		Return True
	EndIf
	If StorageUtil.GetFormValue(PlayerRef, "zadstoredPlugA", None) != None
		Return True
	EndIf
	Return False
EndFunction

; The removal event only validates and queues. The scheduler owns all responses.
Function OnPlayerDeviceRemoved(Armor akInvDev, Keyword akSlotKw)
	DPTController c = Ctrl()
	If c.SessionMode == 0 || !_running || c.ContractDomRef == None || akInvDev == None || PlayerRef == None
		Return
	EndIf
	DPTMinigameManager trial = c.GetMinigameMgr()
	If trial.IsEscapeWagerActive() || trial.IsPunishmentRunning() || c.IsPunishmentActive()
		Return
	EndIf
	; Consume the matching internal unlock token now, before it can expire.
	If c.GetDeviceMgr().IsInternalDeviceRemoval(akInvDev)
		Return
	EndIf
	If PlayerRef.IsDead() || PlayerRef.IsInCombat() || IsDDTempStripActive() || c.GetAnimAdapter().HasActiveOrPendingScene()
		Return
	EndIf
	If c.SexLab != None && c.SexLab.IsActorActive(PlayerRef)
		Return
	EndIf

	EnsureTamperQueue()
	Int epoch = c.SessionEpoch
	Int run = trial.GetRunToken()
	Int i = 0
	While i < _tamperQCount
		Int entry = (_tamperQHead + i) % 8
		If _tamperQDev[entry] == akInvDev && _tamperQEpoch[entry] == epoch
			; A second removal of the same device belongs to the latest trial.
			_tamperQKw[entry] = akSlotKw
			_tamperQRun[entry] = run
			Return
		EndIf
		i += 1
	EndWhile
	If _tamperQCount >= 8
		Return
	EndIf
	Int tail = (_tamperQHead + _tamperQCount) % 8
	_tamperQDev[tail] = akInvDev
	_tamperQKw[tail] = akSlotKw
	_tamperQEpoch[tail] = epoch
	_tamperQRun[tail] = run
	_tamperQCount += 1
	If !_handlingTamper && !c.IsTamperTimerActive()
		c.SetTamperGameTimer(c.GetConfig().GetIniFloat("AntiTamper", "fTamperDelayGameMins", 1.0))
	EndIf
EndFunction

Function TickTamper()
	If _handlingTamper || _tamperQCount <= 0
		Return
	EndIf
	DPTController c = Ctrl()
	Int epoch = c.SessionEpoch
	Int execToken = _tamperExecToken
	If !IsTamperExecutionCurrent(epoch, execToken) || PlayerRef == None || PlayerRef.IsDead()
		ClearTamperQueue()
		Return
	EndIf
	DPTMinigameManager trial = c.GetMinigameMgr()
	If trial.IsEscapeWagerActive() || trial.IsPunishmentRunning() || c.IsPunishmentActive() || IsDDTempStripActive() || c.GetAnimAdapter().HasActiveOrPendingScene() || (c.SexLab != None && c.SexLab.IsActorActive(PlayerRef))
		ClearTamperQueue()
		Return
	EndIf

	Bool waitMore = c.HasOrgasmPermission || Utility.IsInMenuMode() || UI.IsMenuOpen("Dialogue Menu") || PlayerRef.IsInCombat() || c.ContractDomRef.IsInCombat() || BSSNative.IsBusyAction() || IsAnyRitualOrContinuePending()
	If !waitMore && c.Libs != None
		waitMore = c.Libs.IsAnimating(PlayerRef) || (c.Libs.zadNGOrgasmFaction != None && PlayerRef.IsInFaction(c.Libs.zadNGOrgasmFaction))
	EndIf
	If !IsTamperExecutionCurrent(epoch, execToken)
		Return
	EndIf
	If waitMore
		c.SetTamperRetryTimer(c.GetConfig().GetIniFloat("AntiTamper", "fTamperRetrySec", 1.0))
		Return
	EndIf

	_handlingTamper = True
	ProcessTamperQueue(epoch, execToken)
	; Reload or teardown can start a new consumer while the old one resumes.
	If _tamperExecToken == execToken
		_handlingTamper = False
		If _tamperQCount > 0 && IsTamperExecutionCurrent(epoch, execToken) && !c.IsTamperTimerActive()
			c.SetTamperGameTimer(c.GetConfig().GetIniFloat("AntiTamper", "fTamperDelayGameMins", 1.0))
		EndIf
	EndIf
EndFunction

Function ProcessTamperQueue(Int aiEpoch, Int aiExecToken)
	DPTController c = Ctrl()
	DPTDeviceManager devices = c.GetDeviceMgr()
	DPTMinigameManager trial = c.GetMinigameMgr()
	Armor[] missingDevices = new Armor[8]
	Keyword[] missingKeywords = new Keyword[8]
	Int[] missingRuns = new Int[8]
	Int missingCount = 0
	Int batchCount = _tamperQCount
	Int i = 0
	While i < batchCount && IsTamperExecutionCurrent(aiEpoch, aiExecToken)
		Int entry = (_tamperQHead + i) % 8
		Armor dev = _tamperQDev[entry]
		Keyword slot = _tamperQKw[entry]
		Int run = _tamperQRun[entry]
		If dev != None && _tamperQEpoch[entry] == aiEpoch && !devices.IsDeviceActuallyWorn(dev, slot)
			missingDevices[missingCount] = dev
			missingKeywords[missingCount] = slot
			missingRuns[missingCount] = run
			missingCount += 1
		EndIf
		i += 1
	EndWhile
	If !IsTamperExecutionCurrent(aiEpoch, aiExecToken)
		Return
	EndIf
	If missingCount == 0
		DropTamperQueueEntries(batchCount)
		Return
	EndIf

	Int activeRun = trial.GetRunToken()
	If trial.IsEscapeWagerActive() || trial.IsPunishmentRunning() || c.IsPunishmentActive()
		ClearTamperQueue()
		Return
	EndIf
	If trial.IsActive()
		; A trial still in setup has no active run. Never fail a trial for removals from another run.
		i = 0
		While activeRun >= 0 && i < missingCount
			If missingRuns[i] == activeRun
				If trial.FailActiveMinigameForTamper(activeRun, aiEpoch, aiExecToken)
					If IsTamperExecutionCurrent(aiEpoch, aiExecToken)
						ClearTamperQueue()
						c.ClearTamperTimer()
					EndIf
				ElseIf IsTamperExecutionCurrent(aiEpoch, aiExecToken)
					c.SetTamperRetryTimer(c.GetConfig().GetIniFloat("AntiTamper", "fTamperRetrySec", 1.0))
				EndIf
				Return
			EndIf
			i += 1
		EndWhile
		c.SetTamperRetryTimer(c.GetConfig().GetIniFloat("AntiTamper", "fTamperRetrySec", 1.0))
		Return
	EndIf

	DropTamperQueueEntries(batchCount)
	c.AdjustMood(1)
	_sessionTamperCount += 1
	If c.IsDomNearbyForDirector()
		c.GetExecutor().ApproachForTouch(aiEpoch)
	EndIf
	If !IsTamperExecutionCurrent(aiEpoch, aiExecToken)
		Return
	EndIf
	Int result = devices.ResolveTamperBatch(_sessionTamperCount, missingDevices, missingKeywords, missingCount, aiEpoch, aiExecToken)
	If !IsTamperExecutionCurrent(aiEpoch, aiExecToken)
		Return
	EndIf

	DPTAnimationAdapter anim = c.GetAnimAdapter()
	If result == 1
		anim.DomSpeakWithTamperGuard("tamper_reprimand", c.GetDomName() + " catches you and puts the restraint back on.", 2, aiEpoch, aiExecToken)
	ElseIf result == 2
		anim.DomSpeakWithTamperGuard("tamper_escalate", c.GetDomName() + " adds restraints for repeated tampering.", 2, aiEpoch, aiExecToken)
	ElseIf result == 3
		anim.PlayDisciplinarySpankWithTamperGuard("tamper_escalate", c.GetDomName() + " spanks you for tampering with your restraints.", aiEpoch, aiExecToken)
	EndIf
	If (result == 1 || result == 2) && IsTamperExecutionCurrent(aiEpoch, aiExecToken)
		anim.PlayPlayerMoanOnly()
	EndIf
EndFunction

Function RegisterMinigameTamper()
	ClearTamperQueue()
	_sessionTamperCount += 1
EndFunction

Function RegisterCoreEvents()
	RegisterForModEvent("BSS_Orgasm", "OnCoreOrgasm")
	RegisterForModEvent("BSS_Edged", "OnCoreEdged")
	RegisterForModEvent("BSS_ResistStateChanged", "OnCoreResistChanged")
	RegisterForModEvent("BSS_Shocked", "OnCoreShocked")
	RegisterForMenu("Dialogue Menu")
EndFunction

; Only abandon an unanswered player briefing. The selected reply owns
; _ritualWaiting until the menu closes. Never clear a newer briefing.
Event OnMenuClose(String asMenuName)
	if asMenuName != "Dialogue Menu" || _pendingRitualKind != 2 || _pendingRitualReason == 0 || _ritualWaiting
		Return
	EndIf
	Int token = _ritualToken
	Utility.WaitMenuMode(0.25)
	If !UI.IsMenuOpen("Dialogue Menu") && token == _ritualToken && !_ritualWaiting && _pendingRitualKind == 2 && (_pendingRitualReason == 1 || _pendingRitualReason == 2)
		ClearAllPendingRituals()
		Ctrl().SyncGlobals()
	EndIf
EndEvent

Function StartDedicated()
	DPTController c = Ctrl()
	_running = True
	_phase = 0
	_teaseSteps = 0
	_escalationMilestone = 0
	_releaseUrge = 0.0
	_roundOrgasms = 0
	_roundMinigames = 0
	_roundPunishments = 0
	_promptingContinue = False
	ResetTamperCount()
	c.RollSessionThemePreset()

	Bool announcedSetup = RunSetupPhase()
	If !_running
		Return
	EndIf
	If !announcedSetup
		c.GetAnimAdapter().DomSpeak("session_start", "")
	EndIf
	_phase = 1
	ScheduleFirstBeat()
EndFunction

Function StartTravel()
	DPTController c = Ctrl()
	Int myEpoch = c.SessionEpoch
	_running = True
	_phase = 1
	_teaseSteps = 0
	_escalationMilestone = 0
	_promptingContinue = False
	ResetTamperCount()

	Int added = c.GetDeviceMgr().EquipTravelOpeningGear(myEpoch)
	If !_running || c.SessionEpoch != myEpoch
		Return
	EndIf
	String cue = ""
	If added > 0
		cue = c.GetDomName() + " fastens hidden travel toys on you."
	EndIf
	c.GetAnimAdapter().DomSpeak("travel_start", cue)
	If added > 0
		c.GetAnimAdapter().PlayPlayerMoanOnly()
	EndIf
	ScheduleNextBeat()
EndFunction

Function StopDirector()
	CancelReward()
	_running = False
	_phase = 0
	_escalationMilestone = 0
	ResetTamperCount()
	ClearAllPendingRituals()
	Ctrl().ClearDirectorTimer()
EndFunction

; --- Cohesive 5-Stage Opening Outfit Blueprint Setup (replaces slow 1-by-1 opening!) ---
Bool Function RunSetupPhase()
	DPTController c = Ctrl()
	DPTConfigLoader cfg = c.GetConfig()
	Int myEpoch = c.SessionEpoch

	Bool stripped = False
	Float undressChance = cfg.GetStrategyFloat(c.GetStrategyKey() + ".undress_priority", 0.65) * 100.0
	If c.AutoUndress && (Utility.RandomFloat(0.0, 100.0) <= undressChance)
		stripped = c.GetDeviceMgr().UndressPlayerOutfit()
	EndIf
	If c.SessionEpoch != myEpoch || !_running
		Return False
	EndIf

	Int eqCount = c.GetDeviceMgr().EquipOpeningOutfitBlueprint(myEpoch)
	If c.SessionEpoch != myEpoch || !_running
		Return False
	EndIf

	If eqCount > 0
		String ev = "setup_equip_light"
		If c.Strategy == 1
			ev = "setup_equip_exposed"
		ElseIf c.Strategy == 2
			ev = "setup_equip_chastity"
		EndIf
		String sum = c.GetDeviceMgr().GetLastOutfitSummary()
		String cue = c.GetDomName() + " outfits you in " + eqCount + " restraints."
		If sum != ""
			cue = c.GetDomName() + " outfits you in " + eqCount + " restraints (" + sum + ")."
		EndIf
		c.GetAnimAdapter().DomSpeak(ev, cue)
		c.GetAnimAdapter().PlayPlayerMoanOnly()
		Return True
	ElseIf stripped
		c.GetAnimAdapter().DomSpeak("setup_undress", c.GetDomName() + " removes your outer clothing.")
		Return True
	EndIf
	Return False
EndFunction

Function AnnounceEquipTier(Int aiTier)
	DPTController c = Ctrl()
	String ev = "setup_equip_light"
	String cue = c.GetDomName() + " locks a restraint on you."
	If aiTier == 0
		cue = c.GetDomName() + " inserts or fastens a stimulating device."
	ElseIf aiTier == 2
		ev = "escalate_sensory"
		cue = c.GetDomName() + " secures a sensory restraint on you."
	ElseIf aiTier == 3
		ev = "setup_equip_chastity"
		cue = c.GetDomName() + " locks chastity gear on you."
	ElseIf aiTier == 4
		cue = c.GetDomName() + " locks heavy bondage on you."
		If c.Strategy == 1
			ev = "setup_equip_exposed"
		Else
			ev = "setup_equip_heavy"
		EndIf
	EndIf
	c.GetAnimAdapter().DomSpeak(ev, cue)
	c.GetAnimAdapter().PlayPlayerMoanOnly()
EndFunction

Function ScheduleFirstBeat()
	If !_running
		Return
	EndIf
	DPTController c = Ctrl()
	; Comfortable 10-14s pause after opening outfit snaps into place before first tease beat
	c.SetDirectorTimer(c.GetConfig().RandomIniFloat("Director", "fFirstBeatDelayMinSec", 10.0, "fFirstBeatDelayMaxSec", 14.0))
EndFunction

Function ScheduleNextBeat()
	If !_running
		Return
	EndIf
	DPTController c = Ctrl()
	If c.SessionMode == 2
		Float delay = Utility.RandomFloat(c.DedicatedIntervalMin as Float, c.DedicatedIntervalMax as Float)
		c.SetDirectorTimer(delay)
	ElseIf c.SessionMode == 1
		; Travel Loop uses IN-GAME MINUTES (advances naturally with Wait & Fast Travel!)
		Float gameMins = Utility.RandomFloat(c.TravelIntervalMin as Float, c.TravelIntervalMax as Float)
		c.SetDirectorGameTimer(gameMins)
	EndIf
EndFunction

; --- Unified Scene Legality Check: Block Director beats & minigame proposals during SexLab / DD / Combat / Menus! ---
Bool Function IsSceneBusyForDirector()
	DPTController c = Ctrl()
	If PlayerRef == None
		Return True
	EndIf
	If PlayerRef.IsInCombat() || Utility.IsInMenuMode() || UI.IsMenuOpen("Dialogue Menu")
		Return True
	EndIf
	If c.ContractDomRef != None && c.ContractDomRef.IsInCombat()
		Return True
	EndIf
	If c.GetAnimAdapter().HasActiveOrPendingScene()
		Return True
	EndIf
	If c.SexLab != None && (c.SexLab.IsActorActive(PlayerRef) || (c.ContractDomRef != None && c.SexLab.IsActorActive(c.ContractDomRef)))
		Return True
	EndIf
	If BSSNative.IsBusyAction()
		Return True
	EndIf
	If c.Libs != None && (c.Libs.IsAnimating(PlayerRef) || (c.Libs.zadNGOrgasmFaction != None && PlayerRef.IsInFaction(c.Libs.zadNGOrgasmFaction)))
		Return True
	EndIf
	If c.HasOrgasmPermission
		Return True
	EndIf
	Return False
EndFunction

; --- Driven by DPTController unified scheduler (fixes #01) ---
Function TickDirector()
	DPTController c = Ctrl()
	If !_running || c.SessionMode == 0 || c.ExternalBrainEnabled
		Return
	EndIf
	; OnMenuClose owns unanswered briefing cleanup, including in Idle.
	If _tamperQCount > 0 || _handlingTamper
		c.SetDirectorTimer(1.0)
		Return
	EndIf
	; Skip beat cleanly and reschedule if any minigame, punishment, ritual, SexLab scene, or busy state is active!
	If c.GetMinigameMgr().IsActive() || c.GetMinigameMgr().IsPunishmentRunning() || IsAnyRitualOrContinuePending()
		ScheduleNextBeat()
		Return
	EndIf
	If IsSceneBusyForDirector()
		If c.SessionMode == 1
			; Travel beat came due right as a menu/combat/loading finished -> retry shortly instead of wasting the full game-hour wait!
			c.SetDirectorTimer(15.0)
		Else
			ScheduleNextBeat()
		EndIf
		Return
	EndIf
	If !c.IsDomNearbyForDirector()
		c.SetDirectorTimer(15.0)
		Return
	EndIf

	If c.SessionMode == 1
		RunTravelBeat()
	ElseIf c.SessionMode == 2
		RunDedicatedBeat()
	EndIf
	ScheduleNextBeat()
EndFunction

Function RunTravelBeat()
	DPTController c = Ctrl()
	If PlayerRef.IsSneaking()
		Return
	EndIf
	If c.RuleManagementMode == 1 && Utility.RandomInt(1, 100) <= 15
		DomAutonomousRuleAdjust()
	EndIf

	DPTConfigLoader cfg = c.GetConfig()
	Int minigameCutoff = cfg.GetIniInt("Director", "iTravelMinigameChance", 20)
	Int vibrateCutoff = minigameCutoff + cfg.GetIniInt("Director", "iTravelVibrateChance", 35)
	Int inflateCutoff = vibrateCutoff + cfg.GetIniInt("Director", "iTravelInflateChance", 20)
	; The 1-100 roll bounds the cumulative cutoffs and preserves the original priority.
	Int roll = Utility.RandomInt(1, 100)
	If roll <= minigameCutoff && !c.HasOrgasmPermission && c.TrialMeterAvailable()
		If c.GetExecutor().IsInTownOrInn()
			c.GetMinigameMgr().StartMinigameByIndex(4)
		Else
			c.GetMinigameMgr().StartMinigameByIndex(1)
		EndIf
	ElseIf roll <= vibrateCutoff
		c.GetExecutor().ExecuteDDAction("vibrate_low")
	ElseIf roll <= inflateCutoff
		c.GetExecutor().ExecuteDDAction("inflate")
	Else
		c.GetExecutor().ExecuteDirectAction("verbal_tease", False)
	EndIf
EndFunction

Function RunDedicatedBeat()
	DPTController c = Ctrl()
	DPTConfigLoader cfg = c.GetConfig()
	Int myEpoch = c.SessionEpoch
	Float meter = BSSNative.GetOrgasmMeter()
	_teaseSteps += 1
	_releaseUrge += cfg.GetIniFloat("Director", "fReleaseUrgePerBeat", 10.0)

	If c.RuleManagementMode == 1 && _teaseSteps % 4 == 0
		DomAutonomousRuleAdjust()
	EndIf

	Float denialBias = cfg.GetStrategyFloat(c.GetStrategyKey() + ".denial_bias", 0.4)
	Float urgeThreshold = cfg.GetIniFloat("Director", "fReleaseUrgeBase", 45.0) + denialBias * cfg.GetIniFloat("Director", "fReleaseUrgeDenialScale", 35.0)
	Float releaseMinMeter = cfg.GetIniFloat("Director", "fReleaseMinMeter", 70.0)
	If !c.HasOrgasmPermission && _releaseUrge >= urgeThreshold && meter >= releaseMinMeter && c.DomMood <= 1
		GrantOrgasmPermission(False, True, 0)
		Return
	EndIf

	; Phase 1 (Warmup Beats 1-2): immediate hands-on teasing & soulgem wake-up (no slow 1-by-1 gear rolls!)
	If _phase == 1 && _teaseSteps <= 2
		If Utility.RandomInt(1, 100) <= 60
			RunRandomDirectTease()
		Else
			RunRandomDDControl()
		EndIf
		Return
	EndIf

	; Phase 2 Transition (Beat 3 -> Explicit Escalation Milestone with physical approach!)
	If _phase == 1
		_phase = 2
		If _escalationMilestone == 0
			_escalationMilestone = 1
			c.GetExecutor().ApproachForTouch(myEpoch)
			If c.SessionEpoch != myEpoch || !_running
				Return
			EndIf
			Int escTier = c.GetDeviceMgr().EquipPhase2EscalationGear(myEpoch)
			If c.SessionEpoch != myEpoch || !_running
				Return
			EndIf
			If escTier >= 0
				AnnounceEquipTier(escTier)
				Return
			EndIf
		EndIf
	EndIf

	; High-heat Phase 2: proactive minigame trigger if none has run yet this round!
	Int minSteps = cfg.GetIniInt("Director", "iPhase2ProactiveMinSteps", 5)
	Float minMeter = cfg.GetIniFloat("Director", "fPhase2ProactiveMinMeter", 65.0)
	Bool canChallenge = !c.HasOrgasmPermission && c.TrialMeterAvailable()
	If canChallenge && _roundMinigames == 0 && (_teaseSteps >= minSteps || meter >= minMeter)
		If Utility.RandomInt(1, 100) <= cfg.GetIniInt("Director", "iPhase2ProactiveMinigameChance", 55)
			StartContextualMinigame()
			Return
		EndIf
	EndIf

	Float wTease = cfg.GetStrategyFloat(c.GetStrategyKey() + ".tease_weight", 1.1)
	Float wDD = cfg.GetStrategyFloat(c.GetStrategyKey() + ".dd_weight", 1.0)
	Float wMG = 0.0
	If _phase >= 2 && _teaseSteps >= 4 && canChallenge
		wMG = cfg.GetStrategyFloat(c.GetStrategyKey() + ".minigame_weight", 1.0)
	EndIf
	; Opening outfit already dressed the sub -> keep mid-session gear upgrades crisp and purposeful!
	Float wGear = cfg.GetIniFloat("Director", "fMidSessionGearWeight", 0.15)

	Float total = wTease + wDD + wMG + wGear
	Float r = Utility.RandomFloat(0.0, total)

	If r < wTease
		RunRandomDirectTease()
	ElseIf r < (wTease + wDD)
		RunRandomDDControl()
	ElseIf r < (wTease + wDD + wGear)
		c.GetExecutor().ApproachForTouch(myEpoch)
		If c.SessionEpoch != myEpoch || !_running
			Return
		EndIf
		Int tier = c.GetDeviceMgr().EquipPhase2EscalationGear(myEpoch)
		If c.SessionEpoch != myEpoch || !_running
			Return
		EndIf
		If tier >= 0
			AnnounceEquipTier(tier)
		Else
			RunRandomDirectTease()
		EndIf
	Else
		StartContextualMinigame()
	EndIf
EndFunction

Function DomAutonomousRuleAdjust()
	DPTController c = Ctrl()
	If c.DomMood == 2
		If c.Strategy == 0
			If c.AllowHeavyBondage && Utility.RandomInt(0, 1) == 0
				c.Strategy = 1
			Else
				c.Strategy = 2
			EndIf
		EndIf
	ElseIf c.DomMood == 0 && c.Strategy == 2
		c.Strategy = 0
	EndIf
	c.SyncGlobals()
EndFunction

Int Function GetTeasePhase()
	Return _phase
EndFunction

Function RunRandomDirectTease()
	DPTController c = Ctrl()
	String[] pool = new String[7]
	pool[0] = "fondle_breast"
	pool[1] = "tease_nipples"
	pool[2] = "grope_genital"
	pool[3] = "finger_vaginal"
	pool[4] = "spank"
	pool[5] = "kiss_whisper"
	pool[6] = "verbal_tease"
	Int idx = Utility.RandomInt(0, 6)
	c.GetExecutor().ExecuteDirectAction(pool[idx], _phase >= 2)
EndFunction

Function RunRandomDDControl()
	DPTController c = Ctrl()
	Int r = Utility.RandomInt(0, 4)
	If r == 0
		c.GetExecutor().ExecuteDDAction("vibrate_low")
	ElseIf r == 1
		c.GetExecutor().ExecuteDDAction("vibrate_high")
	ElseIf r == 2
		c.GetExecutor().ExecuteDDAction("inflate")
	ElseIf r == 3 && c.AllowShock && _phase >= 2
		c.GetExecutor().ExecuteDDAction("shock_stim")
	Else
		c.GetExecutor().ExecuteDDAction("vibrate_high")
	EndIf
EndFunction

; --- Unified Helper: Wait for Orgasm / DD / SexLab animations to settle + breathing pause ---
Bool Function WaitForAnimationsToSettle(Int aiExpectedEpoch, Bool abWaitForOrgasmStart = False, Bool abRequireDedicated = False)
	DPTController c = Ctrl()
	If abWaitForOrgasmStart
		; Give zadLibs.Orgasm() / SexLab time to enter zadNGOrgasmFaction & IsAnimating right after BSS_Orgasm fires
		Utility.Wait(1.0)
	EndIf
	Float waited = 0.0
	While waited < 60.0 && c.SessionEpoch == aiExpectedEpoch && (!abRequireDedicated || (c.SessionMode == 2 && _running))
		Bool busy = BSSNative.IsBusyAction() || c.GetAnimAdapter().HasActiveOrPendingScene() || Utility.IsInMenuMode() || UI.IsMenuOpen("Dialogue Menu")
		If !busy && c.SexLab != None
			busy = c.SexLab.IsActorActive(PlayerRef) || (c.ContractDomRef != None && c.SexLab.IsActorActive(c.ContractDomRef))
		EndIf
		If !busy && c.Libs != None
			busy = c.Libs.IsAnimating(PlayerRef) || (c.Libs.zadNGOrgasmFaction != None && PlayerRef.IsInFaction(c.Libs.zadNGOrgasmFaction))
		EndIf
		If !busy
			waited = 999.0
		Else
			Utility.Wait(0.5)
			waited += 0.5
		EndIf
	EndWhile
	If c.SessionEpoch != aiExpectedEpoch || (abRequireDedicated && (c.SessionMode != 2 || !_running))
		Return False
	EndIf
	Utility.Wait(c.GetConfig().GetIniFloat("Presentation", "fRitualSettlePauseSec", 1.6))
	Return c.SessionEpoch == aiExpectedEpoch && (!abRequireDedicated || (c.SessionMode == 2 && _running)) && c.ContractDomRef != None && !PlayerRef.IsInCombat()
EndFunction

; --- Unified Blocking Ritual Launcher (Kind: 1=Punish, 2=Minigame, 3=Reward) ---
; Returns: 1=launched dialogue, 0=not applicable upfront (caller may use remote fallback), -1=cancelled/invalidated mid-wait (caller MUST abort!)
Int Function LaunchBlockingRitual(Int aiKind, Int aiSubtype, Int aiReason, Bool abWaitForOrgasm = False, Bool abRequireDedicated = False)
	DPTController c = Ctrl()
	If IsAnyRitualOrContinuePending() || c.ContractDomRef == None
		Return 0
	EndIf
	If aiKind == 2 && (c.GetMinigameMgr().IsActive() || c.GetMinigameMgr().IsPunishmentRunning() || IsSceneBusyForDirector())
		Return 0
	EndIf
	If !c.IsDomNearbyForDirector() || PlayerRef.IsInCombat()
		Return 0
	EndIf

	_ritualToken += 1
	Int myTok = _ritualToken
	Int myEpoch = c.SessionEpoch
	_ritualWaiting = True
	c.SyncGlobals()

	If !WaitForAnimationsToSettle(myEpoch, abWaitForOrgasm, abRequireDedicated)
		If myTok == _ritualToken
			_ritualWaiting = False
			c.SyncGlobals()
		EndIf
		Return -1
	EndIf

	c.GetExecutor().ApproachForTouch(myEpoch)
	If myTok != _ritualToken || c.SessionEpoch != myEpoch || c.ContractDomRef == None || PlayerRef.IsInCombat()
		If myTok == _ritualToken
			_ritualWaiting = False
			c.SyncGlobals()
		EndIf
		Return -1
	EndIf
	If aiKind == 2 && (c.GetMinigameMgr().IsActive() || c.GetMinigameMgr().IsPunishmentRunning() || IsSceneBusyForDirector())
		If myTok == _ritualToken
			_ritualWaiting = False
			c.SyncGlobals()
		EndIf
		Return -1
	EndIf

	_ritualWaiting = False
	_pendingRitualKind = aiKind
	_pendingRitualSubtype = aiSubtype
	_pendingRitualReason = aiReason
	c.SyncGlobals()
	c.GetAnimAdapter().ClearActiveSpeech()

	c.ContractDomRef.Activate(PlayerRef)
	Utility.Wait(0.6)
	If _pendingRitualKind == aiKind && myTok == _ritualToken && c.SessionEpoch == myEpoch && !UI.IsMenuOpen("Dialogue Menu")
		Debug.Notification(c.GetDomName() + " wants a word with you - speak to them when ready.")
	EndIf
	Return 1
EndFunction

; --- Transition B: Director Minigame Proposal Ritual (Dedicated mode -> Blocking Dialogue first!) ---
Function StartContextualMinigame()
	DPTController c = Ctrl()
	If c.GetMinigameMgr().IsActive() || c.GetMinigameMgr().IsPunishmentRunning() || IsAnyRitualOrContinuePending() || IsSceneBusyForDirector()
		Return
	EndIf
	Int mgId = 2
	Bool canEscape = c.GetDeviceMgr().CanStartEscapeWager()
	If c.GetExecutor().IsInTownOrInn() && Utility.RandomInt(0, 2) == 0
		mgId = 4
	ElseIf canEscape
		Int pick = Utility.RandomInt(0, 2)
		If pick == 0
			mgId = 0
		ElseIf pick == 1
			mgId = 2
		Else
			mgId = 3
		EndIf
	Else
		; Skip Escape Wager when <2 escapable slots are free (e.g. Bound & Exposed full outfit)
		If Utility.RandomInt(0, 1) == 0
			mgId = 2
		Else
			mgId = 3
		EndIf
	EndIf
	If c.SessionMode == 2 && c.IsDomNearbyForDirector() && !PlayerRef.IsInCombat()
		Int mgRit = LaunchBlockingRitual(2, mgId, 0, False, True)
		If mgRit != 0
			Return
		EndIf
	EndIf
	c.GetMinigameMgr().StartMinigameByIndex(mgId, False)
EndFunction

Function OnMinigameRitualChoice(Bool abAccepted)
	; Begin fragment: reserve before any cross-script call or latent wait.
	If _pendingRitualKind != 2 || _ritualWaiting
		Return
	EndIf
	_ritualWaiting = True
	Int token = _ritualToken
	Int mgId = _pendingRitualSubtype
	Int reason = _pendingRitualReason
	DPTController c = Ctrl()
	Int epoch = c.SessionEpoch
	Int tries = 0
	While UI.IsMenuOpen("Dialogue Menu") && token == _ritualToken && tries < 300
		Utility.WaitMenuMode(0.10)
		tries += 1
	EndWhile
	Bool stillOpen = UI.IsMenuOpen("Dialogue Menu")
	Bool valid = c.SessionEpoch == epoch && c.ContractDomRef != None
	If token != _ritualToken || !_ritualWaiting || _pendingRitualKind != 2
		Return
	EndIf
	If stillOpen || !valid
		ClearAllPendingRituals()
		c.SyncGlobals()
		If stillOpen && valid
			Debug.Notification("Devious Playtime: Trial cancelled. Close dialogue and try again.")
		EndIf
		Return
	EndIf

	If !abAccepted
		ClearAllPendingRituals()
		c.SyncGlobals()
		If c.SessionMode != 0 && _running
			_teaseSteps = 2
			ScheduleNextBeat()
		EndIf
		Return
	EndIf

	; Keep the reservation through player cooldown checks. These must run
	; before ReserveMinigameStart() makes the manager report IsActive().
	Bool playerChoice = reason == 1 || reason == 2
	Bool allowed = True
	If playerChoice
		allowed = c.GetMenuMgr().CanStartProposedMinigame(True, True)
	EndIf
	If c.SessionEpoch != epoch || token != _ritualToken
		Return
	EndIf
	If !allowed
		ClearAllPendingRituals()
		c.SyncGlobals()
		Return
	EndIf
	DPTMinigameManager games = c.GetMinigameMgr()
	If token != _ritualToken
		Return
	EndIf
	Int reservation = games.ReserveMinigameStart()
	If token != _ritualToken
		games.ReleaseMinigameStart(reservation)
		Return
	EndIf
	ClearAllPendingRituals()
	Int committed = _ritualToken
	c.SyncGlobals()
	If epoch != c.SessionEpoch || committed != _ritualToken
		games.ReleaseMinigameStart(reservation)
		Return
	EndIf
	If reservation < 0
		Debug.Notification("Devious Playtime: Another trial or punishment is active.")
		Return
	EndIf
	games.StartMinigameByIndex(mgId, True, reservation)
	If playerChoice && epoch == c.SessionEpoch && games.IsActive()
		c.GetMenuMgr().RecordTrialCooldown()
	EndIf
EndFunction

; --- Transition A: Punishment Sentencing Ritual (Wait Orgasm -> Dom Judges & Sentences -> Sub 3-Way React -> Dom Comments -> Commit!) ---
Function BeginPunishmentRitual(Int aiPunishType, Int aiReason)
	DPTController c = Ctrl()
	If c.GetMinigameMgr().IsPunishmentRunning() || c.ContractDomRef == None
		Return
	EndIf
	Int pType = aiPunishType
	If pType == 2 && !c.AllowContraption
		pType = Utility.RandomInt(0, 1)
	EndIf
	If c.IsDomNearbyForDirector() && !PlayerRef.IsInCombat()
		Int pRit = LaunchBlockingRitual(1, pType, aiReason, True, False)
		If pRit != 0
			; 1=launched dialogue, -1=cancelled mid-wait (e.g. Safeword) -> NEVER fall back remotely on cancel!
			Return
		EndIf
	EndIf
	; Fallback when Dom is far away or in combat (Travel Loop)
	c.GetMinigameMgr().StartPunishment(pType, False)
EndFunction

Function OnPunishRitualCommit()
	DPTController c = Ctrl()
	If _pendingRitualKind != 1
		Return
	EndIf
	Int pType = _pendingRitualSubtype
	c.GetMinigameMgr().ReservePunishStart()
	ClearAllPendingRituals()
	c.SyncGlobals()
	c.GetMinigameMgr().StartPunishment(pType, True)
EndFunction

; --- Transition C: Orgasm Permission / Reward Ritual (Dom Praises -> Sub Chooses SexLab / Toys / Stay Denied!) ---
; aiRewardReason: 0=DirectorGrant, 1=MinigameWin, 2=PlayerAskGrant
Function GrantOrgasmPermission(Bool abRequestedByPlayer, Bool abSpeakGrant = True, Int aiRewardReason = 0)
	DPTController c = Ctrl()
	If c.HasOrgasmPermission || _rewardPhase != 0 || c.GetMinigameMgr().IsActive() || c.IsPunishmentActive()
		Return
	EndIf
	Int reason = aiRewardReason
	If abRequestedByPlayer
		reason = 2
	EndIf
	If c.IsDomNearbyForDirector() && !PlayerRef.IsInCombat()
		Int rRit = LaunchBlockingRitual(3, reason, 0, False, False)
		If rRit != 0
			; 1=launched dialogue, -1=cancelled mid-wait (e.g. Safeword) -> NEVER grant remotely on cancel!
			Return
		EndIf
	EndIf
	BeginReward(False, False, abSpeakGrant)
EndFunction

Function OnRewardRitualChoice(Int aiChoice)
	DPTController c = Ctrl()
	If _pendingRitualKind != 3
		Return
	EndIf
	ClearAllPendingRituals()
	If aiChoice == 2
		c.SyncGlobals()
		c.AdjustMood(-1)
		_releaseUrge = 0.0
		ScheduleNextBeat()
		Return
	EndIf
	BeginReward(aiChoice == 0, aiChoice == 1, False)
EndFunction

; A reward is one grant, not one event. Only the scheduler settles it.
Function BeginReward(Bool abUseScene, Bool equipToy, Bool speak)
	If _rewardPhase != 0
		Return
	EndIf
	_rewardPhase = 1
	_rewardSerial += 1
	Int serial = _rewardSerial
	DPTController c = Ctrl()
	Int epoch = c.SessionEpoch
	If serial != _rewardSerial || c.ContractDomRef == None
		If serial == _rewardSerial
			CancelReward()
		EndIf
		Return
	EndIf
	_rewardEpoch = epoch
	_rewardSucceeded = False
	_rewardRetried = False
	c.HasOrgasmPermission = True
	BSSNative.SetDenialOverride(False)
	c.SyncGlobals()
	If speak
		c.GetAnimAdapter().DomSpeak("player_perm_grant", "", 2)
	EndIf
	If abUseScene && serial == _rewardSerial && epoch == c.SessionEpoch
		If c.GetAnimAdapter().PlayRewardScene()
			If serial == _rewardSerial
				_rewardPhase = 4
				c.NotifyStatusTimerActive()
			EndIf
			Return
		EndIf
	EndIf
	If equipToy && serial == _rewardSerial && !c.GetDeviceMgr().HasVibratingDevice()
		c.GetMinigameMgr().EnsureVibratingToy(epoch)
	EndIf
	If serial == _rewardSerial && epoch == c.SessionEpoch
		StartRewardPulse(serial, 25)
	EndIf
EndFunction

Function StartRewardPulse(Int serial, Int seconds)
	DPTController c = Ctrl()
	If serial != _rewardSerial || !c.HasOrgasmPermission || c.SessionEpoch != _rewardEpoch
		Return
	EndIf
	_rewardPhase = 1
	c.FlushElapsedTime()
	If serial != _rewardSerial || c.SessionEpoch != _rewardEpoch
		Return
	EndIf
	Bool requested = c.RequestModVibration(5, seconds, True, False, _rewardEpoch)
	If serial != _rewardSerial || c.SessionEpoch != _rewardEpoch
		Return
	EndIf
	If requested
		_rewardPhase = 2
	Else
		; Independent of the short SexLab slice channel. Always time-bound.
		_rewardRemaining = seconds as Float
		_rewardPhase = 3
		BSSNative.SetExternalStimulation("dpt_reward", 5.5)
	EndIf
	c.NotifyStatusTimerActive()
EndFunction

Function CancelReward()
	_rewardSerial += 1
	_rewardPhase = 0
	_rewardSucceeded = False
	_rewardRetried = False
	_rewardRemaining = 0.0
	Ctrl().HasOrgasmPermission = False
	BSSNative.ClearExternalStimulation("dpt_reward")
EndFunction

Function RestoreReward()
	DPTController c = Ctrl()
	If !c.HasOrgasmPermission
		CancelReward()
		Return
	EndIf
	If _rewardPhase == 0 || _rewardPhase == 1
		; A pre-update grant or interrupted preparation cannot replay a request.
		_rewardSerial += 1
		_rewardEpoch = c.SessionEpoch
		_rewardRetried = True
		BSSNative.ClearExternalStimulation("dpt_sl")
		If c.GetAnimAdapter().RewardSceneActive()
			_rewardPhase = 4
		Else
			_rewardPhase = 2
		EndIf
	ElseIf _rewardPhase == 3
		BSSNative.SetExternalStimulation("dpt_reward", 5.5)
	EndIf
EndFunction

Function TickReward()
	DPTController c = Ctrl()
	Int serial = _rewardSerial
	If _rewardPhase == 0 || _rewardPhase == 1
		Return
	EndIf
	If !c.HasOrgasmPermission || c.SessionEpoch != _rewardEpoch || c.ContractDomRef == None
		CancelReward()
		Return
	EndIf
	If _rewardPhase == 2
		If c.RewardVibrationBusy()
			Return
		EndIf
	ElseIf _rewardPhase == 3
		If _rewardRemaining > 0.0
			Return
		EndIf
		BSSNative.ClearExternalStimulation("dpt_reward")
	ElseIf _rewardPhase == 4
		If c.GetAnimAdapter().RewardSceneActive()
			Return
		EndIf
		; A completed/cancelled scene never starts an unsolicited toy retry.
		_rewardRetried = True
	EndIf
	If serial != _rewardSerial
		Return
	EndIf
	If _rewardPhase != 5
		; DD stop and BSS_Orgasm may arrive on different Papyrus stacks.
		_rewardPhase = 5
		_rewardRemaining = 1.0
		Return
	EndIf
	If _rewardRemaining > 0.0
		Return
	EndIf
	; A just-started DD effect may be visible before its queued start event.
	If !_rewardRetried && c.RewardVibrationBusy()
		_rewardPhase = 2
		Return
	EndIf
	If c.Libs != None && c.Libs.zadNGOrgasmFaction != None && PlayerRef.IsInFaction(c.Libs.zadNGOrgasmFaction)
		Return
	EndIf
	If serial != _rewardSerial || c.SessionEpoch != _rewardEpoch
		Return
	EndIf
	If !_rewardSucceeded && !_rewardRetried
		_rewardRetried = True
		StartRewardPulse(serial, 10)
		Return
	EndIf
	Bool completed = _rewardSucceeded
	_rewardPhase = 0
	c.HasOrgasmPermission = False
	If completed
		_roundOrgasms += 1
		c.GetAnimAdapter().DomSpeak("react_orgasm_permitted", "")
	EndIf
	c.SyncGlobals()
	If completed && serial == _rewardSerial && c.SessionEpoch == _rewardEpoch
		TriggerContinueCheckInDialogue()
	ElseIf serial == _rewardSerial && _running
		ScheduleNextBeat()
	EndIf
EndFunction

; --- Minigame Completion ALWAYS Transitions Cleanly Into Reward Ritual (Win) or Punishment Sentencing Ritual (Loss)! ---
Function OnMinigameCompleted(Bool abWon)
	DPTController c = Ctrl()
	_roundMinigames += 1
	If abWon
		_releaseUrge += c.GetConfig().GetIniFloat("Director", "fReleaseUrgePerWin", 25.0)
		GrantOrgasmPermission(False, False, 1)
	Else
		Int pType = 0
		If c.Strategy == 2
			If c.AllowContraption && Utility.RandomInt(0, 1) == 0
				pType = 2
			Else
				pType = 0
			EndIf
		Else
			pType = Utility.RandomInt(0, 2)
		EndIf
		BeginPunishmentRitual(pType, 1)
	EndIf
EndFunction

Function OnPunishmentFinished()
	_roundPunishments += 1
	TriggerContinueCheckInDialogue()
EndFunction

; --- Transition D: Post-Orgasm / Post-Punishment Check-In Dialogue (NO MessageBox!) ---
Bool Function TriggerContinueCheckInDialogue()
	DPTController c = Ctrl()
	If c.SessionMode != 2 || IsAnyRitualOrContinuePending() || !_running
		Return False
	EndIf
	If _roundOrgasms < 1 && _roundPunishments < 1
		Return False
	EndIf

	_ritualToken += 1
	Int myTok = _ritualToken
	Int myEpoch = c.SessionEpoch
	_ritualWaiting = True
	c.SyncGlobals()

	; Wait for orgasm / DD animations to finish + 1.6s breath BEFORE Dom approaches!
	If !WaitForAnimationsToSettle(myEpoch, True, True)
		If myTok == _ritualToken
			_ritualWaiting = False
			c.SyncGlobals()
		EndIf
		Return True
	EndIf

	c.GetExecutor().ApproachForTouch(myEpoch)
	If myTok != _ritualToken || c.SessionEpoch != myEpoch || c.SessionMode != 2 || !_running || c.ContractDomRef == None
		If myTok == _ritualToken
			_ritualWaiting = False
			c.SyncGlobals()
		EndIf
		Return True
	EndIf

	_ritualWaiting = False
	_promptingContinue = True
	c.SyncGlobals()
	c.GetAnimAdapter().ClearActiveSpeech()
	c.ContractDomRef.Activate(PlayerRef)
	Utility.Wait(0.6)
	If _promptingContinue && myTok == _ritualToken && c.SessionEpoch == myEpoch && !UI.IsMenuOpen("Dialogue Menu")
		Debug.Notification(c.GetDomName() + " waits for your answer - speak to them when ready.")
	EndIf
	Return True
EndFunction

; --- Called by DPTDialogueProxy native Blocking Dialogue choice fragments ---
; aiChoice: 0=Keep going, 1=Rest & unlock mod devices, 2=Rest & keep devices
Function OnContinueDialogueChoice(Int aiChoice)
	DPTController c = Ctrl()
	ClearAllPendingRituals()
	If aiChoice == 0
		_roundOrgasms = 0
		_roundMinigames = 0
		_roundPunishments = 0
		_releaseUrge = 0.0
		_teaseSteps = 0
		_escalationMilestone = 0
		_sessionTamperCount = 0
		_phase = 1
		c.RollSessionThemePreset()
		c.SyncGlobals()
		ScheduleFirstBeat()
	ElseIf aiChoice == 1
		c.SyncGlobals()
		c.EndSession(True, False, False)
	Else
		c.SyncGlobals()
		c.EndSession(False, False, False)
	EndIf
EndFunction

; --- Devious Mechanics Core 4 SKSE ModEvent Handlers (fixes R10: Idle granted permission is ALWAYS consumed!) ---
Event OnCoreOrgasm(String asEventName, String asStrArg, Float afNumArg, Form akSender)
	; Record before any cross-script calls. Never consume permission mid-reward.
	If _rewardPhase != 0
		_rewardSucceeded = True
		If _rewardPhase == 5 && _rewardRemaining > 0.0
			_rewardRemaining = 1.0
		EndIf
		Ctrl().GetExecutor().ResetEdgeStreak()
		Return
	EndIf
	DPTController c = Ctrl()
	If c.HasOrgasmPermission
		Return
	EndIf
	If c.SessionMode == 0 && !c.GetMinigameMgr().IsActive() && !c.IsPunishmentActive()
		Return
	EndIf
	If c.IsPunishmentOverload || c.GetMinigameMgr().IsActive()
		c.GetMinigameMgr().OnPlayerOrgasm()
		Return
	EndIf
	c.GetExecutor().ResetEdgeStreak()

	c.AdjustMood(1)
	If c.RuleManagementMode == 1
		DomAutonomousRuleAdjust()
	EndIf
	If c.SessionMode == 2 && !c.IsPunishmentActive()
		; Dedicated Mode: transition cleanly via Punishment Sentencing Ritual Dialogue after orgasm anim finishes!
		Int pType = Utility.RandomInt(0, 2)
		BeginPunishmentRitual(pType, 0)
	Else
		c.GetAnimAdapter().DomSpeak("react_orgasm_violation", "")
	EndIf
EndEvent

Event OnCoreEdged(String asEventName, String asStrArg, Float afNumArg, Form akSender)
	DPTController c = Ctrl()
	If c.SessionMode == 0
		Return
	EndIf
	_releaseUrge += c.GetConfig().GetIniFloat("Director", "fReleaseUrgePerEdge", 14.0)
	c.GetExecutor().NotifyEdged()
	If _edgeTauntRem <= 0.0
		_edgeTauntRem = c.GetConfig().GetIniFloat("General", "fEdgeTauntCooldownSec", 30.0)
		; Priority 0 ambient taunt: never overrides active Red/Green Light or punishment commands (#16)
		c.GetAnimAdapter().DomSpeak("react_edged", "", 0)
	EndIf
EndEvent

Event OnCoreResistChanged(String asEventName, String asStrArg, Float afNumArg, Form akSender)
	DPTController c = Ctrl()
	If c.SessionMode == 0 || afNumArg < 0.5
		Return
	EndIf
	_releaseUrge += c.GetConfig().GetIniFloat("Director", "fReleaseUrgePerResist", 3.0)
	If _resistTauntRem <= 0.0
		_resistTauntRem = c.GetConfig().GetIniFloat("General", "fResistTauntCooldownSec", 40.0)
		; Priority 0 ambient taunt: never overrides active Red/Green Light or punishment commands (#16)
		c.GetAnimAdapter().DomSpeak("react_resist_start", "", 0)
	EndIf
EndEvent

Event OnCoreShocked(String asEventName, String asStrArg, Float afNumArg, Form akSender)
	DPTController c = Ctrl()
	If c.SessionMode == 0
		Return
	EndIf
	If asStrArg == "punish"
		c.GetExecutor().ApplyBreathless()
	EndIf
EndEvent
