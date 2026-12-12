Scriptname DPTAnimationAdapter extends Quest

Actor Property PlayerRef Auto

; --- Track ALL Mod-Started SexLab Threads INCLUDING Pre-StartThread Window ---
Int _sceneAbortToken = 0

Bool _sliceActive = False
Bool _sliceStarted = False
Int _sliceTid = -1
Int _sliceEpoch = -1
Int _sliceGen = 0
sslThreadModel _slicePendingModel = None
sslThreadController _sliceThread = None

Bool _serveActive = False

Int _rewardTid = -1
Int _rewardEpoch = -1
Int _rewardGen = 0
sslThreadModel _rewardPendingModel = None
sslThreadController _rewardThread = None

Int _sliceMaxStages = 1
Float _sliceTargetDelta = 0.0
Float _sliceAppliedDelta = 0.0
Float _sliceCooldownRem = 0.0

; Non-Actor TalkingActivator speech proxy + serialization/priority/auto-clear guard (fixes #01, #15, #16, lingering TACT subtitle)
ObjectReference _speechProxyRef = None
Bool _speechDispatching = False
Bool _speechActive = False
Int _speechSeq = 0
Float _speechClearRem = 0.0
Int _speechPriorityLevel = 0
Float _speechPriorityHoldRem = 0.0

; Track last spoken variant to reduce immediate repeats
String _lastSpeechKey = ""
Int _lastSpeechVar = -1

DPTController Function Ctrl()
	Return (Self as Quest) as DPTController
EndFunction

Bool Function HasActiveOrPendingScene()
	Return _sliceActive || _slicePendingModel != None || _sliceThread != None || _serveActive || _rewardPendingModel != None || _rewardThread != None || _rewardTid >= 0
EndFunction

Function TickCooldown(Float afDt)
	If _sliceCooldownRem > 0.0
		_sliceCooldownRem -= afDt
		If _sliceCooldownRem < 0.0
			_sliceCooldownRem = 0.0
		EndIf
	EndIf
	If _speechPriorityHoldRem > 0.0
		_speechPriorityHoldRem -= afDt
		If _speechPriorityHoldRem <= 0.0
			_speechPriorityHoldRem = 0.0
			_speechPriorityLevel = 0
		EndIf
	EndIf
	If _speechClearRem > 0.0
		_speechClearRem -= afDt
		If _speechClearRem < 0.0
			_speechClearRem = 0.0
		EndIf
	EndIf
EndFunction

Float Function GetNextSpeechTimer()
	Float best = 0.0
	If _speechActive && _speechClearRem > 0.0
		best = _speechClearRem
	EndIf
	If _speechPriorityHoldRem > 0.0 && (best <= 0.0 || _speechPriorityHoldRem < best)
		best = _speechPriorityHoldRem
	EndIf
	Return best
EndFunction

Bool Function NeedsSpeechClear()
	Return _speechActive && !_speechDispatching && _speechClearRem <= 0.05
EndFunction

Function ClearActiveSpeech(Int aiExpectedSeq = -1)
	If _speechDispatching
		Return
	EndIf
	If aiExpectedSeq >= 0 && aiExpectedSeq != _speechSeq
		Return
	EndIf
	DPTController c = Ctrl()
	Int mySeq = _speechSeq
	_speechActive = False
	_speechClearRem = 0.0
	If _speechProxyRef != None && !_speechProxyRef.IsDeleted()
		; Force-interrupt TalkingActivator audio & flush Skyrim's SubtitleManager via empty clearing topic
		If !_speechProxyRef.IsDisabled()
			_speechProxyRef.Disable()
		EndIf
		If mySeq != _speechSeq || _speechDispatching
			Return
		EndIf
		If c.DomSpeechClearTopic != None && c.ContractDomRef != None
			_speechProxyRef.Enable()
			If mySeq != _speechSeq || _speechDispatching
				Return
			EndIf
			_speechProxyRef.Say(c.DomSpeechClearTopic, c.ContractDomRef, False)
			Utility.Wait(0.05)
			If mySeq != _speechSeq || _speechDispatching
				Return
			EndIf
			_speechProxyRef.Disable()
		EndIf
	EndIf
EndFunction

Function OnGameReloadReset()
	_sliceCooldownRem = 0.0
	_speechDispatching = False
	_speechPriorityHoldRem = 0.0
	_speechPriorityLevel = 0
	_speechActive = False
	_speechClearRem = 0.0
	_speechSeq += 1
	If _speechProxyRef != None && !_speechProxyRef.IsDeleted() && !_speechProxyRef.IsDisabled()
		_speechProxyRef.Disable()
	EndIf
	_slicePendingModel = None
	_serveActive = False
	_rewardPendingModel = None
	If !_sliceActive
		_sliceThread = None
		_sliceTid = -1
		_sliceEpoch = -1
	EndIf
EndFunction

Function RegisterSliceHooks()
	RegisterForModEvent("HookAnimationStart_DPT_Slice", "OnSliceStart")
	RegisterForModEvent("HookStageEnd_DPT_Slice", "OnSliceStageEnd")
	RegisterForModEvent("HookAnimationEnd_DPT_Slice", "OnSliceEnd")
	RegisterForModEvent("HookAnimationStart_DPT_Scene", "OnOtherSceneStart")
	RegisterForModEvent("HookAnimationEnd_DPT_Scene", "OnOtherSceneEnd")
EndFunction

ObjectReference Function EnsureSpeechProxy(Actor akAnchor)
	DPTController c = Ctrl()
	If akAnchor == None
		Return None
	EndIf
	TalkingActivator baseProxy = c.SpeechProxyActivator
	If baseProxy == None
		baseProxy = Game.GetFormFromFile(0x00000832, "DeviousPlaytime.esp") as TalkingActivator
		c.SpeechProxyActivator = baseProxy
	EndIf
	If baseProxy == None
		Return None
	EndIf
	If _speechProxyRef == None || _speechProxyRef.IsDeleted()
		_speechProxyRef = akAnchor.PlaceAtMe(baseProxy, 1, True, False)
	EndIf
	If _speechProxyRef != None
		; Always reset active TalkingActivator speech state before a new line so Skyrim never sticks on the previous subtitle!
		If !_speechProxyRef.IsDisabled()
			_speechProxyRef.Disable()
		EndIf
		If _speechProxyRef.GetParentCell() != akAnchor.GetParentCell() || _speechProxyRef.GetDistance(akAnchor) > 256.0
			_speechProxyRef.MoveTo(akAnchor, 0.0, 0.0, 120.0)
		EndIf
		_speechProxyRef.Enable()
	EndIf
	Return _speechProxyRef
EndFunction

; --- Crisp Vanilla Audio Cue for Red/Green Light Phase Changes (No HUD Clutter) ---
Function PlayRGLSignalChime(Bool abIsRed)
	If PlayerRef == None
		Return
	EndIf
	Sound snd = None
	If abIsRed
		; UISkillsStop (0x000604EC) - distinct halt tone for RED LIGHT
		snd = Game.GetFormFromFile(0x000604EC, "Skyrim.esm") as Sound
	Else
		; UISkillsForward (0x000604EA) - distinct forward tone for GREEN LIGHT
		snd = Game.GetFormFromFile(0x000604EA, "Skyrim.esm") as Sound
	EndIf
	If snd != None
		snd.Play(PlayerRef)
	EndIf
EndFunction

; --- Non-blocking Dom dialogue with guarded direct speech and TalkingActivator fallback ---
; aiPriority: 0=ambient taunt (edge/resist), 1=normal beat/action, 2=critical command/lifecycle (RGL, punish, safeword)
Function DomSpeak(String asEventKey, String asActionNotice = "", Int aiPriority = 1)
	DomSpeakWithTamperGuard(asEventKey, asActionNotice, aiPriority, -1, -1)
EndFunction

Bool Function IsTamperFeedbackCurrent(Int aiExpectedEpoch, Int aiExpectedTamperToken)
	Return aiExpectedTamperToken < 0 || Ctrl().GetDirector().IsTamperExecutionCurrent(aiExpectedEpoch, aiExpectedTamperToken)
EndFunction

Function DomSpeakWithTamperGuard(String asEventKey, String asActionNotice, Int aiPriority, Int aiExpectedEpoch, Int aiExpectedTamperToken)
	DPTController c = Ctrl()
	If !IsTamperFeedbackCurrent(aiExpectedEpoch, aiExpectedTamperToken)
		Return
	EndIf
	If asActionNotice != ""
		Debug.Notification(asActionNotice)
	EndIf
	If asEventKey == "" || c.ContractDomRef == None
		Return
	EndIf
	If _speechPriorityHoldRem > 0.0
		c.FlushElapsedTime()
		If _speechPriorityHoldRem > 0.0 && aiPriority < _speechPriorityLevel
			Return
		EndIf
	EndIf

	; Serialize global mutation + Say() so concurrent events never clobber each other's 3-global selection
	Int spin = 0
	While _speechDispatching && spin < 8
		Utility.Wait(0.05)
		If !IsTamperFeedbackCurrent(aiExpectedEpoch, aiExpectedTamperToken)
			Return
		EndIf
		spin += 1
	EndWhile
	If _speechPriorityHoldRem > 0.0 && aiPriority < _speechPriorityLevel
		Return
	EndIf
	If c.ContractDomRef == None
		Return
	EndIf
	_speechDispatching = True

	DPTConfigLoader cfg = c.GetConfig()
	Int evId = cfg.GetSpeechEventId(asEventKey)
	Bool spoken = False
	Bool usedProxy = False
	If evId > 0 && c.DomSpeechTopic != None && c.SpeechEventGlobal != None && c.SpeechToneGlobal != None && c.SpeechVariantGlobal != None
		Int varCount = cfg.GetSpeechVariantCount(asEventKey)
		If varCount < 1
			varCount = 1
		EndIf
		Int chosen = Utility.RandomInt(0, varCount - 1)
		If varCount > 1 && asEventKey == _lastSpeechKey && chosen == _lastSpeechVar
			chosen = (chosen + 1) % varCount
		EndIf
		_lastSpeechKey = asEventKey
		_lastSpeechVar = chosen

		c.SpeechEventGlobal.SetValue(evId as Float)
		c.SpeechToneGlobal.SetValue(c.Tone as Float)
		c.SpeechVariantGlobal.SetValue(chosen as Float)

		Bool useDirect = cfg.GetIniBool("Presentation", "bUseDirectActorSpeech", True)
		Bool nearby = c.IsDomNearby(2048.0)
		Bool inDialogue = UI.IsMenuOpen("Dialogue Menu") || c.ContractDomRef.IsInDialogueWithPlayer()
		If useDirect && nearby
			If !inDialogue && c.ContractDomRef.Is3DLoaded() && !c.ContractDomRef.IsDead() && !c.ContractDomRef.IsDisabled()
				; Clear any leftover remote proxy before Dom speaks directly.
				If _speechActive && _speechProxyRef != None && !_speechProxyRef.IsDeleted() && !_speechProxyRef.IsDisabled()
					_speechProxyRef.Disable()
				EndIf
				_speechActive = False
				_speechClearRem = 0.0
				c.ContractDomRef.Say(c.DomSpeechTopic, None, False)
				spoken = True
			ElseIf inDialogue
				; Skip async speech during active dialogue.
				_speechDispatching = False
				Return
			EndIf
		EndIf
		If !spoken
			ObjectReference proxy = None
			If nearby
				proxy = EnsureSpeechProxy(c.ContractDomRef)
				If proxy != None
					proxy.Say(c.DomSpeechTopic, c.ContractDomRef, False)
					spoken = True
					usedProxy = True
				EndIf
			Else
				proxy = EnsureSpeechProxy(PlayerRef)
				If proxy != None
					proxy.Say(c.DomSpeechTopic, c.ContractDomRef, True)
					spoken = True
					usedProxy = True
				EndIf
			EndIf
		EndIf
	EndIf

	If spoken
		_speechSeq += 1
		If usedProxy
			_speechActive = True
			String sampleLine = cfg.GetDomLine(asEventKey, c.Tone, None, "", "", "")
			Float clearHold = 2.4 + (StringUtil.GetLength(sampleLine) as Float) / 28.0
			Float minHold = cfg.GetIniFloat("Presentation", "fSpeechMinDisplaySec", 3.8)
			Float maxHold = cfg.GetIniFloat("Presentation", "fSpeechMaxDisplaySec", 9.0)
			If maxHold < minHold
				maxHold = minHold
			EndIf
			If clearHold < minHold
				clearHold = minHold
			ElseIf clearHold > maxHold
				clearHold = maxHold
			EndIf
			_speechClearRem = clearHold
		EndIf
		If aiPriority >= 2
			_speechPriorityLevel = aiPriority
			_speechPriorityHoldRem = 2.0
		EndIf
		If usedProxy || aiPriority >= 2
			c.NotifyStatusTimerActive()
		EndIf
	EndIf
	_speechDispatching = False

	If !spoken
		; Use a notification if the speech mapping, topic, or proxy is missing.
		String line = cfg.GetDomLine(asEventKey, c.Tone, c.ContractDomRef, c.GetEffectiveTitle(), c.Safeword, "")
		If line != ""
			Debug.Notification(c.GetDomName() + ": \"" + line + "\"")
		EndIf
	EndIf
EndFunction

; --- Unified FF/FM Suppress Gate (real WornStrapon check shared across Slice/Serve/Reward) ---
String Function BuildSuppressTags(Bool abIsFF)
	DPTController c = Ctrl()
	DPTConfigLoader cfg = c.GetConfig()
	String suppress = cfg.GetAnimString("anim.global_suppress", "Creature,Bestiality,Aggressive,Rape,Forced,Rough,Gore")
	If abIsFF
		Bool domHasStrapon = c.AllowStraponFF && c.SexLab != None && c.ContractDomRef != None && (c.SexLab.WornStrapon(c.ContractDomRef) != None)
		If !domHasStrapon
			String ffSup = cfg.GetAnimString("anim.ff_suppress_male", "Penis,Vaginal,Anal,Blowjob,Handjob,Footjob,Boobjob")
			If ffSup != ""
				suppress = suppress + "," + ffSup
			EndIf
		EndIf
	EndIf
	Return suppress
EndFunction

; --- Filter animations to strictly StageCount >= 2 for safe slice truncation ---
sslBaseAnimation[] Function FilterMultiStage(sslBaseAnimation[] akInput)
	Int count = 0
	Int i = 0
	While i < akInput.Length
		If akInput[i] != None && akInput[i].StageCount >= 2
			count += 1
		EndIf
		i += 1
	EndWhile
	If count == 0
		sslBaseAnimation[] emptyArr = new sslBaseAnimation[1]
		emptyArr[0] = None
		Return emptyArr
	EndIf
	sslBaseAnimation[] res = sslUtility.AnimationArray(count)
	Int w = 0
	i = 0
	While i < akInput.Length && w < count
		If akInput[i] != None && akInput[i].StageCount >= 2
			res[w] = akInput[i]
			w += 1
		EndIf
		i += 1
	EndWhile
	Return res
EndFunction

; --- Separate mandatory action+pairing tags (_req) from optional tags (_opt); ONLY relax _opt! ---
sslBaseAnimation[] Function QueryStrictAnimations(String asReqTags, String asOptTags, String asSuppress, Bool abMultiStageOnly)
	DPTController c = Ctrl()
	sslBaseAnimation[] raw
	If asReqTags == ""
		sslBaseAnimation[] emptyRes = new sslBaseAnimation[1]
		emptyRes[0] = None
		Return emptyRes
	EndIf

	If asOptTags != ""
		raw = c.SexLab.GetAnimationsByTags(2, asReqTags + "," + asOptTags, asSuppress, True)
		If abMultiStageOnly && raw.Length > 0
			sslBaseAnimation[] ms1 = FilterMultiStage(raw)
			If ms1.Length > 0 && ms1[0] != None
				Return ms1
			EndIf
			raw = new sslBaseAnimation[1]
			raw[0] = None
		EndIf
	EndIf

	If raw.Length == 0 || raw[0] == None
		raw = c.SexLab.GetAnimationsByTags(2, asReqTags, asSuppress, True)
	EndIf
	If abMultiStageOnly
		Return FilterMultiStage(raw)
	EndIf
	Return raw
EndFunction

; --- Layer 1: Zero-Pause Spoken Dom Dirty Talk + Concise Action Cue + Voiced Moan + 6s Horny Anim ---
Function PresentLayer1Event(String asEventKey, String asActionNotice = "", Bool abSpank = False)
	DomSpeak(asEventKey, asActionNotice)
	PlayIdleHornyReaction(abSpank)
EndFunction

Function PlayPlayerMoanOnly()
	DPTController c = Ctrl()
	If c.Libs == None || PlayerRef == None
		Return
	EndIf
	Int arousal = BSSNative.GetOrgasmMeter() as Int
	Int osl = c.GetPlayerArousal() as Int
	If osl > arousal
		arousal = osl
	EndIf
	If arousal < 30
		arousal = 30
	ElseIf arousal > 100
		arousal = 100
	EndIf
	If c.SexLab != None
		c.Libs.SexlabMoan(PlayerRef, arousal)
	Else
		c.Libs.Moan(PlayerRef, arousal)
	EndIf
EndFunction

Function PlayIdleHornyReaction(Bool abSpank = False)
	PlayIdleHornyReactionInternal(abSpank, -1, -1)
EndFunction

Function PlayIdleHornyReactionInternal(Bool abSpank, Int aiExpectedEpoch, Int aiExpectedTamperToken)
	DPTController c = Ctrl()
	If c.Libs == None || PlayerRef == None
		Return
	EndIf
	; Always play moan audio (gagged muffled sound OR SexLab voice moan) unless in combat!
	If !PlayerRef.IsInCombat()
		PlayPlayerMoanOnly()
	EndIf
	If BSSNative.IsResisting() || BSSNative.IsBusyAction() || PlayerRef.IsInCombat()
		Return
	EndIf
	If c.CLibs != None && c.CLibs.GetDevice(PlayerRef) != None
		Return
	EndIf
	If abSpank
		Game.ShakeCamera(PlayerRef, 0.2, 0.15)
	EndIf
	; Ownership-safe timed cancellable third-person horny animation (fixes #20: never leak cancellable flag!)
	If c.Libs.IsAnimating(PlayerRef) || PlayerRef.IsSwimming() || PlayerRef.IsOnMount() || PlayerRef.GetCurrentScene() != None || PlayerRef.GetSitState() != 0
		Return
	EndIf
	If c.SexLab != None && c.SexLab.ValidateActor(PlayerRef) < 0
		Return
	EndIf
	String animName = "DDZazHornyA"
	If BSSNative.GetOrgasmMeter() >= 75.0
		animName = "DDZazHornyD"
	EndIf
	Int myEpoch = c.SessionEpoch
	Bool[] camState = c.Libs.StartThirdPersonAnimation(PlayerRef, animName, True)
	If !c.Libs.IsAnimating(PlayerRef)
		Return
	EndIf
	c.Libs.PlayerIsInCancellableAnimation = True
	Float remaining = c.GetConfig().GetIniFloat("Presentation", "fHornyAnimDurationSec", 5.0)
	While remaining > 0.0 && c.SessionEpoch == myEpoch && IsTamperFeedbackCurrent(aiExpectedEpoch, aiExpectedTamperToken) && c.Libs.IsAnimating(PlayerRef)
		Float step = 0.5
		If remaining < step
			step = remaining
		EndIf
		Utility.Wait(step)
		remaining -= step
	EndWhile
	If c.Libs.IsAnimating(PlayerRef)
		c.Libs.EndThirdPersonAnimation(PlayerRef, camState, True)
	EndIf
EndFunction

; --- Non-SexLab Disciplinary Spank (Slap da Butt SE -> DDZazHorny fallback; NEVER triggers SexLab orgasm!) ---
Function PlayDisciplinarySpank(String asDlgEvent, String asActionNotice = "", Int aiExpectedEpoch = -1)
	PlayDisciplinarySpankWithTamperGuard(asDlgEvent, asActionNotice, aiExpectedEpoch, -1)
EndFunction

Function PlayDisciplinarySpankWithTamperGuard(String asDlgEvent, String asActionNotice, Int aiExpectedEpoch, Int aiExpectedTamperToken)
	DPTController c = Ctrl()
	If c.ContractDomRef == None || PlayerRef == None
		Return
	EndIf
	If (aiExpectedEpoch >= 0 && c.SessionEpoch != aiExpectedEpoch) || !IsTamperFeedbackCurrent(aiExpectedEpoch, aiExpectedTamperToken)
		Return
	EndIf
	Int myEpoch = c.SessionEpoch
	Actor origDom = c.ContractDomRef

	Bool playedSlap = False
	If c.UseSlapDaButt && Game.GetModByName("ButtSlap.esp") != 255
		If !BSSNative.IsResisting() && !BSSNative.IsBusyAction() && !PlayerRef.IsInCombat() && (c.CLibs == None || c.CLibs.GetDevice(PlayerRef) == None)
			_ButtSlap bs = Game.GetFormFromFile(0x00000D62, "ButtSlap.esp") as _ButtSlap
			If bs != None && bs.CriticalCheckPassed()
				DomSpeakWithTamperGuard(asDlgEvent, asActionNotice, 2, myEpoch, aiExpectedTamperToken)
				; Re-verify epoch and contracted Dom right before external animation call (guards Safeword mid-wait!)
				If c.SessionEpoch != myEpoch || c.ContractDomRef != origDom || !IsTamperFeedbackCurrent(myEpoch, aiExpectedTamperToken) || origDom == None || PlayerRef.IsInCombat()
					Return
				EndIf
				PlayPlayerMoanOnly()
				bs.DoButtSlap(origDom)
				playedSlap = True
			EndIf
		EndIf
	EndIf

	If !playedSlap
		DomSpeakWithTamperGuard(asDlgEvent, asActionNotice, 2, myEpoch, aiExpectedTamperToken)
		If c.SessionEpoch != myEpoch || c.ContractDomRef != origDom || !IsTamperFeedbackCurrent(myEpoch, aiExpectedTamperToken)
			Return
		EndIf
		PlayIdleHornyReactionInternal(True, myEpoch, aiExpectedTamperToken)
	EndIf

	If c.SessionEpoch != myEpoch || c.ContractDomRef != origDom || !IsTamperFeedbackCurrent(myEpoch, aiExpectedTamperToken)
		Return
	EndIf
	; Apply light spanking sensation capped below the configured limit so a disciplinary slap never accidentally causes an orgasm
	DPTConfigLoader cfg = c.GetConfig()
	Float delta = cfg.GetIniFloat("AntiTamper", "fDisciplinarySpankBaseDelta", 6.0) * BSSNative.GetSensitivity() * c.MasochismMultiplier
	Float cur = BSSNative.GetOrgasmMeter()
	Float room = cfg.GetIniFloat("AntiTamper", "fDisciplinarySpankMeterCap", 92.0) - cur
	If room < 0.0
		room = 0.0
	EndIf
	If delta > room
		delta = room
	EndIf
	If delta > 0.0
		BSSNative.AddOrgasmProgress(delta)
	EndIf
	BSSNative.AddZoneSensitivity(3, cfg.GetIniFloat("AntiTamper", "fDisciplinarySpankSensDelta", 0.015))
EndFunction

; --- Layer 2: Slap da Butt SE OR Event-Driven SLAL Foreplay Slice ---
Bool Function TryPlayLayer2(String asActionId, Float afTargetDelta, String asDlgEvent, String asActionNotice = "", Int aiExpectedEpoch = -1)
	DPTController c = Ctrl()
	DPTConfigLoader cfg = c.GetConfig()
	If aiExpectedEpoch >= 0 && c.SessionEpoch != aiExpectedEpoch
		Return False
	EndIf
	Int myEpoch = c.SessionEpoch

	; 2A. Slap da Butt SE soft integration
	If asActionId == "spank" && c.UseSlapDaButt && Game.GetModByName("ButtSlap.esp") != 255
		If !BSSNative.IsResisting() && !BSSNative.IsBusyAction() && !PlayerRef.IsInCombat() && (c.CLibs == None || c.CLibs.GetDevice(PlayerRef) == None)
			_ButtSlap bs = Game.GetFormFromFile(0x00000D62, "ButtSlap.esp") as _ButtSlap
			If bs != None && bs.CriticalCheckPassed()
				DomSpeak(asDlgEvent, asActionNotice)
				PlayPlayerMoanOnly()
				bs.DoButtSlap(c.ContractDomRef)
				If c.SessionEpoch != myEpoch
					Return False
				EndIf
				BSSNative.AddOrgasmProgress(afTargetDelta)
				Return True
			EndIf
		EndIf
	EndIf

	; 2B. Event-driven SexLab Foreplay Slice
	If c.SexLab == None || _sliceActive || _slicePendingModel != None || c.ContractDomRef == None
		Return False
	EndIf
	If c.Layer2SliceChance <= 0 || Utility.RandomInt(1, 100) > c.Layer2SliceChance
		Return False
	EndIf
	If _sliceCooldownRem > 0.0
		Return False
	EndIf
	If PlayerRef.IsInCombat() || BSSNative.IsBusyAction() || (c.CLibs != None && c.CLibs.GetDevice(PlayerRef) != None)
		Return False
	EndIf
	If !c.SexLab.ActorLib.CanAnimate(PlayerRef) || !c.SexLab.ActorLib.CanAnimate(c.ContractDomRef)
		Return False
	EndIf

	Bool isFF = (c.ContractDomRef.GetActorBase().GetSex() == 1)
	String prefix = "anim." + asActionId + ".fm"
	If isFF
		prefix = "anim." + asActionId + ".ff"
	EndIf
	String reqTags = cfg.GetAnimString(prefix + "_req", "")
	String optTags = cfg.GetAnimString(prefix + "_opt", "")
	String suppress = BuildSuppressTags(isFF)

	sslBaseAnimation[] anims = QueryStrictAnimations(reqTags, optTags, suppress, True)
	If anims.Length == 0 || anims[0] == None
		Return False
	EndIf

	RegisterSliceHooks()
	Int myAbort = _sceneAbortToken
	sslThreadModel model = c.SexLab.NewThread()
	If model == None
		Return False
	EndIf

	; Publish ownership IMMEDIATELY after NewThread() so safeword/OOC can abort during prep window (fixes #12)
	_sliceGen += 1
	Int myGen = _sliceGen
	_slicePendingModel = model
	_sliceTid = model.tid
	_sliceEpoch = myEpoch
	_sliceActive = True
	_sliceStarted = False
	_sliceThread = None
	_sliceMaxStages = cfg.GetAnimInt("anim." + asActionId + ".stages", 1)
	_sliceTargetDelta = afTargetDelta
	_sliceAppliedDelta = 0.0
	_sliceCooldownRem = 60.0

	Int pPos = model.AddActor(PlayerRef, False)
	Int dPos = model.AddActor(c.ContractDomRef, False)
	If pPos < 0 || dPos < 0 || myAbort != _sceneAbortToken || c.SessionEpoch != myEpoch || myGen != _sliceGen
		TerminateThreadOrModel(None, model, model.tid)
		CleanupSliceState(myGen)
		Return False
	EndIf

	model.SetAnimations(anims)
	model.DisableLeadIn(True)
	model.DisableBedUse(True)
	Bool[] noStrip = new Bool[33]
	model.SetStrip(PlayerRef, noStrip)
	model.SetStrip(c.ContractDomRef, noStrip)
	model.SetHook("DPT_Slice")

	If myAbort != _sceneAbortToken || c.SessionEpoch != myEpoch || myGen != _sliceGen
		TerminateThreadOrModel(None, model, model.tid)
		CleanupSliceState(myGen)
		Return False
	EndIf

	BSSNative.SetOrgasmDeferred(True)
	sslThreadController thread = model.StartThread()

	If myAbort != _sceneAbortToken || c.SessionEpoch != myEpoch || myGen != _sliceGen
		If thread != None
			thread.EndAnimation(False)
		Else
			TerminateThreadOrModel(None, model, model.tid)
		EndIf
		CleanupSliceState(myGen)
		Return False
	EndIf
	If _slicePendingModel == model
		_slicePendingModel = None
	EndIf
	If thread == None
		CleanupSliceState(myGen)
		Return False
	EndIf

	_sliceThread = thread
	_sliceTid = thread.tid

	DomSpeak(asDlgEvent, asActionNotice)
	Return True
EndFunction

Event OnSliceStart(Int aiTid, Bool abHasPlayer)
	DPTController c = Ctrl()
	If !_sliceActive || aiTid != _sliceTid || _sliceEpoch != c.SessionEpoch
		If abHasPlayer && c.SexLab != None
			sslThreadController stale = c.SexLab.GetController(aiTid)
			If stale != None
				stale.EndAnimation(False)
			EndIf
		EndIf
		Return
	EndIf
	_sliceStarted = True
	c.SetSliceTimer(1.0)
EndEvent

Function TickSlice()
	If !_sliceActive || !_sliceStarted
		Return
	EndIf
	DPTController c = Ctrl()
	If _sliceEpoch != c.SessionEpoch
		AbortAllModScenes()
		Return
	EndIf
	Float remaining = _sliceTargetDelta - _sliceAppliedDelta
	If remaining > 0.05
		Float step = _sliceTargetDelta / 10.0
		If step < 0.8
			step = 0.8
		EndIf
		If step > remaining
			step = remaining
		EndIf
		If !c.HasOrgasmPermission && !c.IsPunishmentOverload
			Float cap = c.GetConfig().GetActionFloat("slice.max_meter_cap", 92.0)
			Float cur = BSSNative.GetOrgasmMeter()
			Float room = cap - cur
			If room < 0.0
				room = 0.0
			EndIf
			If step > room
				step = room
			EndIf
		EndIf
		If step > 0.0
			BSSNative.AddOrgasmProgress(step)
			_sliceAppliedDelta += step
		EndIf
	EndIf
	If _sliceActive
		c.SetSliceTimer(1.0)
	EndIf
EndFunction

Event OnSliceStageEnd(Int aiTid, Bool abHasPlayer)
	DPTController c = Ctrl()
	If !_sliceActive || aiTid != _sliceTid || _sliceEpoch != c.SessionEpoch
		Return
	EndIf
	If c.SexLab == None
		Return
	EndIf
	sslThreadController thread = c.SexLab.GetController(aiTid)
	If thread != None
		Int maxSafeStage = _sliceMaxStages
		If thread.Animation != None && maxSafeStage >= thread.Animation.StageCount
			maxSafeStage = thread.Animation.StageCount - 1
		EndIf
		If maxSafeStage < 1
			maxSafeStage = 1
		EndIf
		If thread.Stage >= maxSafeStage
			thread.EndAnimation(False)
		EndIf
	EndIf
EndEvent

Event OnSliceEnd(Int aiTid, Bool abHasPlayer)
	If aiTid == _sliceTid
		CleanupSliceState()
	EndIf
EndEvent

Event OnOtherSceneStart(Int aiTid, Bool abHasPlayer)
	DPTController c = Ctrl()
	Bool validReward = (_rewardTid == aiTid && _rewardEpoch == c.SessionEpoch)
	If !validReward
		If abHasPlayer && c.SexLab != None
			sslThreadController stale = c.SexLab.GetController(aiTid)
			If stale != None
				stale.EndAnimation(False)
			EndIf
		EndIf
	EndIf
EndEvent

Event OnOtherSceneEnd(Int aiTid, Bool abHasPlayer)
	If aiTid == _rewardTid || (_rewardThread != None && _rewardThread.tid == aiTid)
		DPTController c = Ctrl()
		Int myEpoch = c.SessionEpoch
		Int myGen = _rewardGen
		_rewardThread = None
		_rewardTid = -1
		_rewardEpoch = -1
		; Allow any concurrent HookOrgasmStart -> BSS_Orgasm handler to consume permission first
		Utility.Wait(0.35)
		If c.SessionEpoch == myEpoch && myGen == _rewardGen && c.HasOrgasmPermission
			; Player manually ended/cancelled the reward SexLab scene without orgasming -> revoke permission
			c.HasOrgasmPermission = False
			BSSNative.ClearExternalStimulation("dpt_sl")
			c.SyncGlobals()
			Debug.Notification("Orgasm permission ended with the scene.")
		EndIf
	EndIf
EndEvent

Function TerminateThreadOrModel(sslThreadController akThread, sslThreadModel akPending, Int aiTid)
	DPTController c = Ctrl()
	If akThread != None
		akThread.EndAnimation(False)
		Return
	EndIf
	If akPending != None
		sslThreadController castCtrl = akPending as sslThreadController
		If castCtrl != None
			castCtrl.EndAnimation(False)
			Return
		EndIf
	EndIf
	If aiTid >= 0 && c.SexLab != None
		sslThreadController byId = c.SexLab.GetController(aiTid)
		If byId != None
			byId.EndAnimation(False)
		EndIf
	EndIf
EndFunction

Function AbortAllModScenes()
	DPTController c = Ctrl()
	_sceneAbortToken += 1
	_sliceGen += 1
	_rewardGen += 1
	_serveActive = False
	c.ClearSliceTimer()

	TerminateThreadOrModel(_sliceThread, _slicePendingModel, _sliceTid)
	TerminateThreadOrModel(_rewardThread, _rewardPendingModel, _rewardTid)

	_slicePendingModel = None
	_rewardPendingModel = None
	_rewardThread = None
	_rewardTid = -1
	_rewardEpoch = -1
	CleanupSliceState(-1)
EndFunction

Function CleanupSliceState(Int aiExpectedGen = -1)
	If aiExpectedGen >= 0 && aiExpectedGen != _sliceGen
		Return
	EndIf
	DPTController c = Ctrl()
	c.ClearSliceTimer()
	_sliceActive = False
	_sliceStarted = False
	_sliceTid = -1
	_sliceEpoch = -1
	_slicePendingModel = None
	_sliceThread = None
	_sliceTargetDelta = 0.0
	_sliceAppliedDelta = 0.0
	BSSNative.ClearExternalStimulation("dpt_sl")
	BSSNative.SetOrgasmDeferred(False)
EndFunction

; --- Layer 3: Serve via ZaZ Boot-Licking Short Animation (Submissive Lola style, zero SexLab orgasm risk!) ---
Function PlayServeScene()
	DPTController c = Ctrl()
	If c.ContractDomRef == None || c.Libs == None || _serveActive
		Return
	EndIf
	Int myEpoch = c.SessionEpoch
	Int myAbort = _sceneAbortToken

	If PlayerRef.IsInCombat() || PlayerRef.IsSwimming() || PlayerRef.IsOnMount() || PlayerRef.GetSitState() != 0 || PlayerRef.GetCurrentScene() != None || BSSNative.IsResisting() || BSSNative.IsBusyAction() || c.Libs.IsAnimating(PlayerRef) || (c.CLibs != None && c.CLibs.GetDevice(PlayerRef) != None)
		PlayPlayerMoanOnly()
		Return
	EndIf

	_serveActive = True
	Actor dom = c.ContractDomRef
	Bool positioned = False
	If dom.GetParentCell() == PlayerRef.GetParentCell() && !dom.IsInCombat()
		If dom.GetSitState() >= 3
			Debug.SendAnimationEvent(dom, "IdleForceDefaultState")
		EndIf
		Float angleZ = PlayerRef.GetAngleZ()
		dom.MoveTo(PlayerRef, 75.0 * Math.Sin(angleZ), 75.0 * Math.Cos(angleZ), 0.0, False)
		dom.SetAngle(0.0, 0.0, angleZ + 180.0)
		dom.SetLookAt(PlayerRef)
		positioned = True
	EndIf

	String animName = "ZapLickFeet"
	If PlayerRef.WornHasKeyword(c.Libs.zad_DeviousYoke) || PlayerRef.WornHasKeyword(c.Libs.zad_DeviousYokeBB)
		animName = "ZapYokePose08"
	ElseIf PlayerRef.WornHasKeyword(c.Libs.zad_DeviousHeavyBondage)
		animName = "ZapWriPose08"
	EndIf

	Bool[] camState = c.Libs.StartThirdPersonAnimation(PlayerRef, animName, True)
	If c.Libs.IsAnimating(PlayerRef)
		c.Libs.PlayerIsInCancellableAnimation = True
		PlayPlayerMoanOnly()
		Float waited = 0.0
		While waited < 6.5 && c.SessionEpoch == myEpoch && myAbort == _sceneAbortToken && !PlayerRef.IsInCombat() && c.Libs.IsAnimating(PlayerRef)
			Utility.Wait(0.5)
			waited += 0.5
		EndWhile
		If c.Libs.IsAnimating(PlayerRef)
			c.Libs.EndThirdPersonAnimation(PlayerRef, camState, True)
		EndIf
	Else
		PlayPlayerMoanOnly()
	EndIf

	If positioned && dom != None
		dom.ClearLookAt()
	EndIf
	_serveActive = False
EndFunction

; --- Layer 3: Full SexLab Reward Scene ---
Bool Function PlayRewardScene()
	DPTController c = Ctrl()
	DPTConfigLoader cfg = c.GetConfig()
	If c.SexLab == None || c.ContractDomRef == None || _rewardPendingModel != None || _rewardThread != None
		Return False
	EndIf
	If c.CLibs != None && c.CLibs.GetDevice(PlayerRef) != None
		Return False
	EndIf
	If !c.SexLab.ActorLib.CanAnimate(PlayerRef) || !c.SexLab.ActorLib.CanAnimate(c.ContractDomRef)
		Return False
	EndIf

	Int myEpoch = c.SessionEpoch
	Bool isFF = (c.ContractDomRef.GetActorBase().GetSex() == 1)
	String prefix = "anim.reward.fm"
	If isFF
		prefix = "anim.reward.ff"
	EndIf
	String reqTags = cfg.GetAnimString(prefix + "_req", "")
	String optTags = cfg.GetAnimString(prefix + "_opt", "")
	String suppress = BuildSuppressTags(isFF)

	sslBaseAnimation[] anims = QueryStrictAnimations(reqTags, optTags, suppress, False)
	If anims.Length == 0 || anims[0] == None
		Return False
	EndIf
	RegisterSliceHooks()
	Int myAbort = _sceneAbortToken
	sslThreadModel model = c.SexLab.NewThread()
	If model == None
		Return False
	EndIf
	_rewardGen += 1
	Int myGen = _rewardGen
	_rewardPendingModel = model
	_rewardTid = model.tid
	_rewardEpoch = myEpoch
	_rewardThread = None

	Int pPos = model.AddActor(PlayerRef, False)
	Int dPos = model.AddActor(c.ContractDomRef, False)
	If pPos < 0 || dPos < 0 || myAbort != _sceneAbortToken || c.SessionEpoch != myEpoch || myGen != _rewardGen
		TerminateThreadOrModel(None, model, model.tid)
		If myGen == _rewardGen
			_rewardPendingModel = None
			_rewardTid = -1
			_rewardEpoch = -1
			_rewardThread = None
		EndIf
		Return False
	EndIf

	model.SetAnimations(anims)
	model.DisableLeadIn(True)
	Bool[] noStrip = new Bool[33]
	model.SetStrip(PlayerRef, noStrip)
	model.SetHook("DPT_Scene")

	If myAbort != _sceneAbortToken || c.SessionEpoch != myEpoch || myGen != _rewardGen
		TerminateThreadOrModel(None, model, model.tid)
		If myGen == _rewardGen
			_rewardPendingModel = None
			_rewardTid = -1
			_rewardEpoch = -1
			_rewardThread = None
		EndIf
		Return False
	EndIf

	sslThreadController thread = model.StartThread()
	If myAbort != _sceneAbortToken || c.SessionEpoch != myEpoch || myGen != _rewardGen
		If thread != None
			thread.EndAnimation(False)
		Else
			TerminateThreadOrModel(None, model, model.tid)
		EndIf
		If myGen == _rewardGen
			_rewardPendingModel = None
			_rewardTid = -1
			_rewardEpoch = -1
			_rewardThread = None
		EndIf
		Return False
	EndIf
	If _rewardPendingModel == model
		_rewardPendingModel = None
	EndIf
	If thread == None
		_rewardTid = -1
		_rewardEpoch = -1
		Return False
	EndIf
	_rewardThread = thread
	_rewardTid = thread.tid
	Return True
EndFunction
