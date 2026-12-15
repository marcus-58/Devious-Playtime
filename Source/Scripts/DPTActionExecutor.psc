Scriptname DPTActionExecutor extends Quest

Actor Property PlayerRef Auto

; --- Countdown-based Status Tracking (exact expiry, immune to process restart) ---
Int _lastStimZone = -1
Float _lastStimWindowRem = 0.0
Int _flushedZone = -1
Float _flushedRem = 0.0

Float _breathlessRem = 0.0
Int _consecutiveEdges = 0
Int _recentSpanks = 0
Float _lastSpankWindowRem = 0.0

Bool _publicTremorActive = False

DPTController Function Ctrl()
	Return (Self as Quest) as DPTController
EndFunction

Float Function GetNextStatusExpiry()
	Float soonest = 0.0
	If _flushedRem > 0.0 && (soonest <= 0.0 || _flushedRem < soonest)
		soonest = _flushedRem
	EndIf
	If _breathlessRem > 0.0 && (soonest <= 0.0 || _breathlessRem < soonest)
		soonest = _breathlessRem
	EndIf
	Return soonest
EndFunction

Function CheckStatusTimers(Float afDt)
	DPTController c = Ctrl()
	If _lastStimWindowRem > 0.0
		_lastStimWindowRem -= afDt
		If _lastStimWindowRem <= 0.0
			_lastStimWindowRem = 0.0
			_lastStimZone = -1
		EndIf
	EndIf
	If _lastSpankWindowRem > 0.0
		_lastSpankWindowRem -= afDt
		If _lastSpankWindowRem <= 0.0
			_lastSpankWindowRem = 0.0
			_recentSpanks = 0
		EndIf
	EndIf
	If _flushedRem > 0.0
		_flushedRem -= afDt
		If _flushedRem <= 0.0
			ClearFlushedZone()
		EndIf
	ElseIf _flushedZone >= 0
		ClearFlushedZone()
	EndIf
	If _breathlessRem > 0.0
		_breathlessRem -= afDt
		If _breathlessRem <= 0.0
			_breathlessRem = 0.0
			If c.BreathlessSpell != None && PlayerRef.HasSpell(c.BreathlessSpell)
				PlayerRef.RemoveSpell(c.BreathlessSpell)
			EndIf
		EndIf
	ElseIf c.BreathlessSpell != None && PlayerRef.HasSpell(c.BreathlessSpell)
		PlayerRef.RemoveSpell(c.BreathlessSpell)
	EndIf
EndFunction

Function ApplyFlushedZone(Int aiZone)
	If aiZone < 0 || aiZone > 5
		Return
	EndIf
	DPTController c = Ctrl()
	Float window = c.GetConfig().GetActionFloat("status.flushed_window", 60.0)
	Float dur = c.GetConfig().GetActionFloat("status.flushed_duration", 90.0)

	If _lastStimZone == aiZone && _lastStimWindowRem > 0.0
		_flushedZone = aiZone
		_flushedRem = dur
		If c.FlushedZoneSpell != None && !PlayerRef.HasSpell(c.FlushedZoneSpell)
			PlayerRef.AddSpell(c.FlushedZoneSpell, False)
		EndIf
		c.NotifyStatusTimerActive()
	EndIf
	_lastStimZone = aiZone
	_lastStimWindowRem = window
EndFunction

Bool Function IsZoneFlushed(Int aiZone)
	Return _flushedZone >= 0 && _flushedZone == aiZone && _flushedRem > 0.0
EndFunction

Function ClearFlushedZone()
	DPTController c = Ctrl()
	_flushedZone = -1
	_flushedRem = 0.0
	If c.FlushedZoneSpell != None && PlayerRef.HasSpell(c.FlushedZoneSpell)
		PlayerRef.RemoveSpell(c.FlushedZoneSpell)
	EndIf
EndFunction

Function ApplyBreathless()
	DPTController c = Ctrl()
	_breathlessRem = c.GetConfig().GetActionFloat("status.breathless_duration", 50.0)
	If c.BreathlessSpell != None && !PlayerRef.HasSpell(c.BreathlessSpell)
		PlayerRef.AddSpell(c.BreathlessSpell, False)
	EndIf
	c.NotifyStatusTimerActive()
EndFunction

Bool Function IsInTownOrInn()
	Location loc = PlayerRef.GetCurrentLocation()
	If loc == None
		Return False
	EndIf
	Keyword kwCity = Game.GetFormFromFile(0x00013168, "Skyrim.esm") as Keyword
	Keyword kwTown = Game.GetFormFromFile(0x00013166, "Skyrim.esm") as Keyword
	Keyword kwInn = Game.GetFormFromFile(0x0001CB87, "Skyrim.esm") as Keyword
	If (kwCity != None && loc.HasKeyword(kwCity)) || (kwTown != None && loc.HasKeyword(kwTown)) || (kwInn != None && loc.HasKeyword(kwInn))
		Return True
	EndIf
	Return False
EndFunction

Function UpdatePublicTremorState()
	DPTController c = Ctrl()
	Bool shouldRun = c.GetMinigameMgr().IsPublicShowActive() || (c.SessionMode == 1 && c.TravelPublicTremor)
	Bool inPublic = shouldRun && IsInTownOrInn()
	_publicTremorActive = inPublic
	If c.PublicTremorSpell != None
		If inPublic && !PlayerRef.HasSpell(c.PublicTremorSpell)
			PlayerRef.AddSpell(c.PublicTremorSpell, False)
		ElseIf !inPublic && PlayerRef.HasSpell(c.PublicTremorSpell)
			PlayerRef.RemoveSpell(c.PublicTremorSpell)
		EndIf
	EndIf
EndFunction

Bool Function IsPublicTremorActive()
	Return _publicTremorActive
EndFunction

Function NotifyEdged()
	_consecutiveEdges += 1
	If _consecutiveEdges >= 2
		ApplyBreathless()
	EndIf
EndFunction

Function ResetEdgeStreak()
	_consecutiveEdges = 0
EndFunction

Function ClearAllStatusEffects()
	DPTController c = Ctrl()
	ClearFlushedZone()
	_lastStimZone = -1
	_lastStimWindowRem = 0.0
	_breathlessRem = 0.0
	_consecutiveEdges = 0
	_recentSpanks = 0
	_lastSpankWindowRem = 0.0
	_publicTremorActive = False
	If c.BreathlessSpell != None && PlayerRef.HasSpell(c.BreathlessSpell)
		PlayerRef.RemoveSpell(c.BreathlessSpell)
	EndIf
	If c.PublicTremorSpell != None && PlayerRef.HasSpell(c.PublicTremorSpell)
		PlayerRef.RemoveSpell(c.PublicTremorSpell)
	EndIf
EndFunction

Bool Function ApproachForTouch(Int aiExpectedEpoch)
	DPTController c = Ctrl()
	Actor dom = c.ContractDomRef
	If dom == None || PlayerRef == None || c.SessionEpoch != aiExpectedEpoch
		Return False
	EndIf
	DPTConfigLoader cfg = c.GetConfig()
	Float touchDistance = cfg.GetIniFloat("General", "fApproachTouchDistance", 220.0)
	Float maxDistance = cfg.GetIniFloat("General", "fApproachMaxDistance", 1200.0)
	If maxDistance < touchDistance
		maxDistance = touchDistance
	EndIf
	If PlayerRef.GetDistance(dom) <= touchDistance
		Return True
	EndIf
	If PlayerRef.GetDistance(dom) > maxDistance
		Return False
	EndIf
	dom.PathToReference(PlayerRef, 1.0)
	Float remaining = cfg.GetIniFloat("General", "fApproachTimeoutSec", 4.0)
	While remaining > 0.0 && PlayerRef.GetDistance(dom) > touchDistance && !PlayerRef.IsInCombat() && c.SessionEpoch == aiExpectedEpoch
		Float step = 0.5
		If remaining < step
			step = remaining
		EndIf
		Utility.Wait(step)
		remaining -= step
	EndWhile
	If c.SessionEpoch != aiExpectedEpoch
		Return False
	EndIf
	Return PlayerRef.GetDistance(dom) <= touchDistance + 40.0
EndFunction

; --- 7 Non-DD Direct Actions (fixes R02 epoch re-check across every blocking wait!) ---
Bool Function ExecuteDirectAction(String asActionId, Bool abAllowLayer2 = True, Bool abSuppressSpeech = False)
	CheckStatusTimers(0.0)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	DPTConfigLoader cfg = c.GetConfig()
	If libs == None || c.ContractDomRef == None
		Return False
	EndIf

	Int myEpoch = c.SessionEpoch
	Bool hadSession = (c.SessionMode != 0)
	DPTAnimationAdapter adapter = c.GetAnimAdapter()
	Int attempt = adapter.BeginInteraction(asActionId)

	If asActionId != "verbal_tease" && !ApproachForTouch(myEpoch)
		If c.SessionEpoch != myEpoch || (hadSession && c.SessionMode == 0) || c.ContractDomRef == None
			Return False
		EndIf
		adapter.TraceAttempt(attempt, "approach failed -> verbal_tease")
		asActionId = "verbal_tease"
	EndIf
	If c.SessionEpoch != myEpoch || (hadSession && c.SessionMode == 0) || c.ContractDomRef == None
		Return False
	EndIf

	Int zone = cfg.GetActionInt("act." + asActionId + ".zone", -1)
	Float sensDelta = cfg.GetActionFloat("act." + asActionId + ".sens", 0.0)
	Float baseDelta = cfg.GetActionFloat("act." + asActionId + ".delta", 5.0)
	String dlgEvent = "act_" + asActionId

	Bool blockedByChastity = False
	Float mChastity = 1.0
	Float mGear = 1.0

	If asActionId == "fondle_breast" || asActionId == "tease_nipples"
		If c.GetDeviceMgr().IsBreastBlockedByBra()
			blockedByChastity = True
			mChastity = cfg.GetActionFloat("mult.chastity_blocked", 0.35)
			dlgEvent = "act_fondle_breast_blocked"
		ElseIf asActionId == "tease_nipples" && PlayerRef.WornHasKeyword(libs.zad_DeviousPiercingsNipple)
			mGear = cfg.GetActionFloat("mult.nipple_gear", 1.30)
		EndIf
	ElseIf asActionId == "grope_genital"
		If c.GetDeviceMgr().IsChannelBlockedByBelt(False)
			blockedByChastity = True
			mChastity = cfg.GetActionFloat("mult.chastity_blocked", 0.35)
			dlgEvent = "act_grope_genital_blocked"
		ElseIf PlayerRef.WornHasKeyword(libs.zad_DeviousPiercingsVaginal)
			mGear = cfg.GetActionFloat("mult.genital_gear", 1.25)
		EndIf
	ElseIf asActionId == "finger_vaginal"
		If c.GetDeviceMgr().IsChannelBlockedByBelt(False)
			adapter.TraceAttempt(attempt, "device=belt -> DD vibration")
			Return ExecuteDDAction("vibrate_high")
		EndIf
	ElseIf asActionId == "spank"
		mGear = c.MasochismMultiplier
	ElseIf asActionId == "kiss_whisper"
		If c.IsPlayerOralBlocked()
			mChastity = cfg.GetActionFloat("mult.gag_tease", 0.80)
			dlgEvent = "act_gag_tease"
		EndIf
		If PlayerRef.WornHasKeyword(libs.zad_DeviousBlindfold)
			mChastity *= cfg.GetActionFloat("mult.blindfold_surprise", 1.15)
		EndIf
	ElseIf asActionId == "verbal_tease"
		If BSSNative.IsResisting()
			baseDelta = cfg.GetActionFloat("act.verbal_tease.resist_delta", 5.0)
		EndIf
	EndIf

	Float mVulnerable = 1.0
	Bool isVulnerableBonus = False
	If asActionId != "verbal_tease" && !blockedByChastity && PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage)
		mVulnerable = cfg.GetActionFloat("mult.vulnerable_exposed", 1.20)
		isVulnerableBonus = True
	EndIf

	Float mStatus = 1.0
	If zone >= 0 && IsZoneFlushed(zone)
		mStatus *= cfg.GetActionFloat("mult.flushed_zone", 1.25)
	EndIf
	If _publicTremorActive && asActionId == "verbal_tease"
		mStatus *= cfg.GetActionFloat("mult.public_tremor", 1.15)
	EndIf

	Float finalDelta = baseDelta * BSSNative.GetSensitivity() * mChastity * mVulnerable * mStatus * mGear

	If isVulnerableBonus && Utility.RandomInt(0, 2) == 0
		dlgEvent = "act_vulnerable_extra"
	EndIf

	String domName = c.GetDomName()
	String actionNotice = domName + " teases you."
	If asActionId == "fondle_breast"
		If blockedByChastity
			actionNotice = domName + " presses against your chastity bra."
		Else
			actionNotice = domName + " fondles your breasts."
		EndIf
	ElseIf asActionId == "tease_nipples"
		If blockedByChastity
			actionNotice = domName + " taps your chastity bra."
		Else
			actionNotice = domName + " pinches your nipples."
		EndIf
	ElseIf asActionId == "grope_genital"
		If blockedByChastity
			actionNotice = domName + " presses against your chastity belt."
		Else
			actionNotice = domName + " gropes between your thighs."
		EndIf
	ElseIf asActionId == "finger_vaginal"
		actionNotice = domName + " fingers you."
	ElseIf asActionId == "spank"
		actionNotice = domName + " spanks you."
	ElseIf asActionId == "kiss_whisper"
		If c.IsPlayerOralBlocked()
			actionNotice = domName + " teases your gag."
		Else
			actionNotice = domName + " kisses your neck and whispers."
		EndIf
	ElseIf asActionId == "verbal_tease"
		actionNotice = domName + " teases you verbally."
	EndIf

	If abSuppressSpeech
		dlgEvent = ""
	EndIf

	Bool playedLayer2 = False
	If asActionId == "verbal_tease"
		adapter.TraceAttempt(attempt, "light: verbal only")
	ElseIf blockedByChastity || (asActionId == "kiss_whisper" && c.IsPlayerOralBlocked())
		adapter.TraceAttempt(attempt, "light: device blocks contact")
	ElseIf !abAllowLayer2
		adapter.TraceAttempt(attempt, "light: warmup")
	Else
		playedLayer2 = adapter.TryInteraction(asActionId, finalDelta, dlgEvent, actionNotice, myEpoch, attempt)
		If c.SessionEpoch != myEpoch || (hadSession && c.SessionMode == 0)
			Return False
		EndIf
	EndIf

	If !playedLayer2
		c.GetAnimAdapter().PresentLayer1Event(dlgEvent, actionNotice, asActionId == "spank")
		If c.SessionEpoch != myEpoch || (hadSession && c.SessionMode == 0) || c.ContractDomRef == None
			Return False
		EndIf
		BSSNative.AddOrgasmProgress(finalDelta)
	EndIf

	; Apply zone sensitivity, flushed status & spank streak ONLY after verifying epoch is still valid
	If asActionId == "spank"
		If _lastSpankWindowRem > 0.0
			_recentSpanks += 1
		Else
			_recentSpanks = 1
		EndIf
		_lastSpankWindowRem = 45.0
		If _recentSpanks >= 3
			ApplyBreathless()
		EndIf
	ElseIf asActionId == "kiss_whisper" && PlayerRef.WornHasKeyword(libs.zad_DeviousBlindfold)
		BSSNative.AddZoneSensitivity(5, cfg.GetActionFloat("act.kiss_whisper.blindfold_sens", 0.020))
	EndIf
	If zone >= 0 && sensDelta > 0.0
		BSSNative.AddZoneSensitivity(zone, sensDelta)
		ApplyFlushedZone(zone)
	EndIf
	Return True
EndFunction

; --- Non-blocking Red/Green Light Sneak Inflate/Pulse (spoken Dom line + concise factual cue!) ---
Function ExecuteSneakInflateOrPulse(Int aiExpectedEpoch)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || c.ContractDomRef == None || c.SessionEpoch != aiExpectedEpoch
		Return
	EndIf
	String domName = c.GetDomName()
	Bool hasInfVag = PlayerRef.WornHasKeyword(libs.zad_kw_InflatablePlugVaginal)
	Bool hasInfAn = PlayerRef.WornHasKeyword(libs.zad_kw_InflatablePlugAnal)
	If hasInfVag && (!hasInfAn || Utility.RandomInt(0, 1) == 0)
		c.GetAnimAdapter().DomSpeak("dd_inflate", domName + " inflates your vaginal plug.")
		libs.InflateVaginalPlug(PlayerRef, 1)
		BSSNative.AddZoneSensitivity(0, 0.03)
		ApplyFlushedZone(0)
	ElseIf hasInfAn
		c.GetAnimAdapter().DomSpeak("dd_inflate", domName + " inflates your anal plug.")
		libs.InflateAnalPlug(PlayerRef, 1)
		BSSNative.AddZoneSensitivity(3, 0.03)
		ApplyFlushedZone(3)
	Else
		c.GetAnimAdapter().DomSpeak("dd_vibrate_high", domName + " triggers a high vibration pulse.")
		c.RequestModVibration(4, 10, True, True, aiExpectedEpoch)
	EndIf
EndFunction

; --- 5 DD-Linked Actions (zero-pause spoken Dom dialogue + concise factual notifications!) ---
Bool Function ExecuteDDAction(String asDDAction, Bool abNonBlocking = False, Bool abSuppressSpeech = False)
	CheckStatusTimers(0.0)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || c.ContractDomRef == None
		Return False
	EndIf

	Int myEpoch = c.SessionEpoch
	Bool hadSession = (c.SessionMode != 0)
	Bool hasVib = c.GetDeviceMgr().HasVibratingDevice()
	String domName = c.GetDomName()

	If asDDAction == "vibrate_low" || asDDAction == "vibrate_high"
		If !hasVib
			If abNonBlocking
				Return False
			EndIf
			Return ExecuteDirectAction("verbal_tease", False)
		EndIf
		Int strength = 2
		Int dur = 18
		String ev = "dd_vibrate_low"
		String notice = domName + " activates low vibrations."
		If asDDAction == "vibrate_high"
			strength = Utility.RandomInt(4, 5)
			dur = 22
			ev = "dd_vibrate_high"
			notice = domName + " activates intense vibrations."
		EndIf
		If abSuppressSpeech
			ev = ""
		EndIf
		; Start vibration immediately alongside Dom's spoken line so sensation matches speech!
		c.GetAnimAdapter().DomSpeak(ev, notice)
		c.RequestModVibration(strength, dur, True, False, myEpoch)
		If _publicTremorActive
			BSSNative.AddOrgasmProgress(4.5 * BSSNative.GetSensitivity())
		EndIf
		If !abNonBlocking
			c.GetAnimAdapter().PlayIdleHornyReaction(False)
		EndIf
		Return True
	ElseIf asDDAction == "inflate"
		Bool hasInfVag = PlayerRef.WornHasKeyword(libs.zad_kw_InflatablePlugVaginal)
		Bool hasInfAn = PlayerRef.WornHasKeyword(libs.zad_kw_InflatablePlugAnal)
		If hasInfVag && (!hasInfAn || Utility.RandomInt(0, 1) == 0)
			c.GetAnimAdapter().DomSpeak("dd_inflate", domName + " inflates your vaginal plug.")
			libs.InflateVaginalPlug(PlayerRef, 1)
			BSSNative.AddZoneSensitivity(0, 0.03)
			ApplyFlushedZone(0)
			If !abNonBlocking
				c.GetAnimAdapter().PlayIdleHornyReaction(False)
			EndIf
			Return True
		ElseIf hasInfAn
			c.GetAnimAdapter().DomSpeak("dd_inflate", domName + " inflates your anal plug.")
			libs.InflateAnalPlug(PlayerRef, 1)
			BSSNative.AddZoneSensitivity(3, 0.03)
			ApplyFlushedZone(3)
			If !abNonBlocking
				c.GetAnimAdapter().PlayIdleHornyReaction(False)
			EndIf
			Return True
		EndIf
		Return ExecuteDDAction("vibrate_low", abNonBlocking)
	ElseIf asDDAction == "deflate"
		If PlayerRef.WornHasKeyword(libs.zad_kw_InflatablePlugVaginal)
			String defEvV = "dd_deflate"
			If abSuppressSpeech
				defEvV = ""
			EndIf
			c.GetAnimAdapter().DomSpeak(defEvV, domName + " deflates your vaginal plug.")
			libs.DeflateVaginalPlug(PlayerRef, 1)
			Return True
		ElseIf PlayerRef.WornHasKeyword(libs.zad_kw_InflatablePlugAnal)
			String defEvA = "dd_deflate"
			If abSuppressSpeech
				defEvA = ""
			EndIf
			c.GetAnimAdapter().DomSpeak(defEvA, domName + " deflates your anal plug.")
			libs.DeflateAnalPlug(PlayerRef, 1)
			Return True
		EndIf
		Return False
	ElseIf asDDAction == "shock_stim" || asDDAction == "shock_punish"
		If !c.AllowShock
			Return ExecuteDDAction("vibrate_high", abNonBlocking)
		EndIf
		c.GetAnimAdapter().DomSpeak("dd_" + asDDAction, domName + " shocks your devices.")
		libs.ShockActor(PlayerRef)
		Return True
	EndIf
	Return False
EndFunction
