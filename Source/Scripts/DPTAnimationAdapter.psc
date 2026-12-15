Scriptname DPTAnimationAdapter extends Quest

Actor Property PlayerRef Auto

; --- Track ALL Mod-Started SexLab Threads INCLUDING Pre-StartThread Window ---
Int _sceneAbortToken = 0

Bool _sliceActive = False
Bool _sliceStarted = False
Int _sliceTid = -1
Int _sliceEpoch = -1
Int _sliceGen = 0
Int _interactionSerial = 0
Int _sliceAttempt = 0
String _sliceHook = ""
String _sliceLine = ""
String _sliceNotice = ""
Bool _sliceSpank = False
Bool _sliceClosing = False
Bool _sliceEnding = False
Actor _sliceDom = None
sslBaseAnimation[] _sliceChoices
sslThreadModel _slicePendingModel = None
sslThreadController _sliceThread = None

Bool _serveActive = False

Int _rewardTid = -1
Int _rewardEpoch = -1
Int _rewardGen = 0
Int _rewardAttempt = 0
Bool _rewardStopping = False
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
	_serveActive = False
	_rewardPendingModel = None
	If _sliceActive
		If _sliceHook == ""
			; A 1.1.0 save may contain a live, unsuffixed scene.
			_sliceHook = "DPT_Slice"
			_sliceDom = Ctrl().ContractDomRef
		EndIf
		If _sliceStarted && !_sliceEnding && SliceCurrent(_sliceGen) && MatchesSlice(_sliceThread)
			RegisterAttempt(_sliceHook)
			BSSNative.SetOrgasmDeferred(True)
			Ctrl().SetSliceTimer(1.0)
		Else
			FinishSlice(_sliceGen, "reload invalidated pending or stale scene", True, False)
		EndIf
	Else
		_slicePendingModel = None
		_sliceThread = None
		_sliceTid = -1
		_sliceEpoch = -1
	EndIf
EndFunction

Function RegisterSliceHooks()
	UnregisterForModEvent("HookAnimationStart_DPT_Slice")
	UnregisterForModEvent("HookStageEnd_DPT_Slice")
	UnregisterForModEvent("HookAnimationEnd_DPT_Slice")
	RegisterForModEvent("HookAnimationStart_DPT_Scene", "OnOtherSceneStart")
	RegisterForModEvent("HookAnimationEnd_DPT_Scene", "OnOtherSceneEnd")
	RegisterForModEvent("HookStageStart_DPT_Scene", "OnRewardSelection")
	RegisterForModEvent("HookAnimationChange_DPT_Scene", "OnRewardSelection")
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

; Shared FF exclusions for short interactions and full rewards.
String Function StrapTags()
	Return "Strapon,Strap-On,Dildo"
EndFunction

String Function BuildSuppressTags(Bool abIsFF)
	Return SceneSuppressTags(abIsFF, False)
EndFunction

String Function SceneSuppressTags(Bool abIsFF, Bool manualFF)
	DPTController c = Ctrl()
	DPTConfigLoader cfg = c.GetConfig()
	String suppress = cfg.GetAnimString("anim.global_suppress", "Creature,Bestiality,Aggressive,Rape,Forced,Rough,Gore")
	If abIsFF
		If !c.AllowStraponFF
			suppress += "," + StrapTags()
		EndIf
		Bool domHasStrapon = c.AllowStraponFF && c.SexLab != None && c.ContractDomRef != None && (c.SexLab.WornStrapon(c.ContractDomRef) != None)
		If !domHasStrapon
			String standard = "Penis,Vaginal,Anal,Blowjob,Handjob,Footjob,Boobjob"
			String ffSup = cfg.GetAnimString("anim.ff_suppress_male", standard)
			; Some two-female hand animations use Vaginal for the target area.
			; Keep global exclusions and any custom FF policy intact.
			If manualFF && ffSup == standard
				ffSup = "Penis,Anal,Blowjob,Handjob,Footjob,Boobjob"
			EndIf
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
	Int sample = c.GetPlayerArousal() as Int
	If sample > arousal
		arousal = sample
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
Int Function BeginInteraction(String actionId)
	DPTController c = Ctrl()
	If !c.GetConfig().GetIniBool("Presentation", "bTraceInteractions", False)
		Return 0
	EndIf
	_interactionSerial += 1
	Int attempt = _interactionSerial
	Int phase = c.GetDirector().GetTeasePhase()
	String pair = "FM"
	If c.ContractDomRef.GetActorBase().GetSex() == 1
		pair = "FF"
	EndIf
	TraceAttempt(attempt, "action=" + actionId + " phase=" + phase + " pair=" + pair + " cooldown=" + _sliceCooldownRem)
	Return attempt
EndFunction

Function TraceAttempt(Int attempt, String detail)
	If attempt > 0 && DPTNative.IsNativeLoaded()
		DPTNative.TraceInteraction(attempt, detail)
	EndIf
EndFunction

; Do not edit SexLab's cached array. The player must occupy the first female slot.
sslBaseAnimation[] Function QuerySliceGroup(String tags, String suppress, Bool isFF, Int attempt, Bool manualFF = False)
	; Apply the exception per query, including custom alternative groups.
	If manualFF && PapyrusUtil.StringSplit(tags).Find("Fingering") < 0
		suppress += ",Vaginal"
	EndIf
	sslBaseAnimation[] raw = Ctrl().SexLab.GetAnimationsByTags(2, tags, suppress, True)
	sslBaseAnimation[] valid = sslUtility.AnimationArray(raw.Length)
	Int i = 0
	Int count = 0
	Int paired = 0
	While i < raw.Length
		sslBaseAnimation item = raw[i]
		If item && item.PositionCount == 2 && item.FemalePosition(0) && ((isFF && item.FemalePosition(1)) || (!isFF && item.MalePosition(1)))
			paired += 1
			If item.StageCount >= 2 && item.FetchPositionStage(0, 1) != "" && item.FetchPositionStage(1, 1) != "" && item.FetchPositionStage(0, 2) != "" && item.FetchPositionStage(1, 2) != ""
				valid[count] = item
				count += 1
			EndIf
		EndIf
		i += 1
	EndWhile
	If attempt > 0
		TraceAttempt(attempt, "tags=" + tags + " excluded=" + suppress + " raw=" + raw.Length + " paired=" + paired + " multistage=" + count)
	EndIf
	If count == raw.Length
		Return valid
	EndIf
	Return TrimPool(valid, count)
EndFunction

; Require an action tag even in custom configurations.
Bool Function HasActionTag(String tags)
	String[] parts = PapyrusUtil.StringSplit(tags)
	Int i = parts.Length
	While i > 0
		i -= 1
		String part = parts[i]
		If part != "" && part != "Foreplay" && part != "FF" && part != "FM" && part != "MF" && part != "Lesbian" && part != "Straight" && part != "Sex" && part != "LeadIn"
			Return True
		EndIf
	EndWhile
	Return False
EndFunction

sslBaseAnimation[] Function QuerySlice(String actionId, Bool isFF, Int attempt, String mustHave = "", String exclude = "")
	DPTConfigLoader cfg = Ctrl().GetConfig()
	String prefix = "anim." + actionId + ".fm"
	If isFF
		prefix = "anim." + actionId + ".ff"
	EndIf
	sslBaseAnimation[] result
	If cfg.GetAnimString(prefix + "_mode") == "light"
		TraceAttempt(attempt, "light: configured light-only action")
		Return result
	EndIf
	String required = cfg.GetAnimString(prefix + "_req")
	If required == "" || !HasActionTag(required)
		TraceAttempt(attempt, "light: missing or generic " + prefix + "_req")
		Return result
	EndIf
	String optional = cfg.GetAnimString(prefix + "_opt")
	Bool manualFF = isFF && (actionId == "grope_genital" || actionId == "finger_vaginal")
	String suppress = SceneSuppressTags(isFF, manualFF)
	If manualFF
		suppress += ",Fisting,Penis,Strapon,Strap-On,SexToy,Futa,Futanari"
	EndIf
	; Avoid mixed-act entries that may start with an unrelated scene.
	suppress += ",Furniture,InvisFurn,Anal,Blowjob,Handjob,Footjob,Boobjob,Cunnilingus,69,Tribbing,Dildo"
	If actionId != "finger_vaginal" && actionId != "grope_genital"
		suppress += ",Vaginal"
	EndIf
	If actionId == "kiss_whisper"
		suppress += ",Fingering,Masturbation,Spanking"
	EndIf
	; Re-query only after a device conflict. Keep the action and role
	; requirements on every branch, including customized alternatives.
	If exclude != ""
		suppress += "," + exclude
	EndIf
	String extra = ""
	If mustHave != ""
		extra = "," + mustHave
	EndIf
	If optional != ""
		result = QuerySliceGroup(required + "," + optional + extra, suppress, isFF, attempt, manualFF)
		If result.Length > 0
			Return result
		EndIf
	EndIf
	result = QuerySliceGroup(required + extra, suppress, isFF, attempt, manualFF)
	If result.Length > 0
		Return result
	EndIf
	Int n = 1
	While n <= 2
		String alt = cfg.GetAnimString(prefix + "_alt" + n)
		If alt != "" && alt != required && HasActionTag(alt)
			result = QuerySliceGroup(alt + extra, suppress, isFF, attempt, manualFF)
			If result.Length > 0
				TraceAttempt(attempt, "matched alternative " + n)
				Return result
			EndIf
		EndIf
		n += 1
	EndWhile
	TraceAttempt(attempt, "light: no eligible animation")
	Return result
EndFunction

; Utility Plus populates actor restrictions in AddActor, before StartThread
; can substitute a default pool and begin equipping the actors. Plain SexLab
; has no such alias API. Leave its registry and both global filters untouched.
sslBaseAnimation[] Function CompatiblePool(sslThreadModel model, Actor partner, sslBaseAnimation[] pool, Int attempt, String actionId = "", Bool isFF = False)
	If Game.GetModByName("SexLab UtilityPlus.esp") == 255
		Return pool
	EndIf
	If !model.Config || !(model.Config.ManageZadFilter || model.Config.ManageZazFilter)
		Return pool
	EndIf
	sslActorAlias playerSlot = model.ActorAlias(PlayerRef)
	sslActorAlias partnerSlot = model.ActorAlias(partner)
	If !playerSlot || !partnerSlot
		TraceAttempt(attempt, "device filter missing actor alias")
		Return sslUtility.AnimationArray(0)
	EndIf
	String[] blocked = PapyrusUtil.MergeStringArray(playerSlot.GetForbiddenTags(), partnerSlot.GetForbiddenTags(), True)
	String[] needed = PapyrusUtil.MergeStringArray(playerSlot.GetRequiredTags(), partnerSlot.GetRequiredTags(), True)
	If playerSlot.GetRestricted() && partnerSlot.GetRestricted()
		needed = PapyrusUtil.PushString(needed, "SubSub")
	EndIf
	If !blocked.Length && !needed.Length
		Return pool
	EndIf
	sslBaseAnimation[] allowed = sslUtility.AnimationArray(pool.Length)
	Int count = 0
	Int i = 0
	While i < pool.Length
		sslBaseAnimation item = pool[i]
		If item && (!blocked.Length || !item.HasOneTag(blocked)) && (!needed.Length || item.HasAllTag(needed))
			allowed[count] = item
			count += 1
		EndIf
		i += 1
	EndWhile
	If attempt > 0
		TraceAttempt(attempt, "device filter required=" + PapyrusUtil.StringJoin(needed) + " forbidden=" + PapyrusUtil.StringJoin(blocked) + " retained=" + count + "/" + pool.Length)
	EndIf
	If count == pool.Length
		Return pool
	EndIf
	If count == 0 && actionId != ""
		Return QuerySlice(actionId, isFF, attempt, PapyrusUtil.StringJoin(needed), PapyrusUtil.StringJoin(blocked))
	EndIf
	Return TrimPool(allowed, count)
EndFunction

sslBaseAnimation[] Function TrimPool(sslBaseAnimation[] items, Int count)
	sslBaseAnimation[] trimmed = sslUtility.AnimationArray(count)
	While count > 0
		count -= 1
		trimmed[count] = items[count]
	EndWhile
	Return trimmed
EndFunction

Bool Function LightReason(Int attempt, String reason)
	TraceAttempt(attempt, "light: " + reason)
	Return False
EndFunction

Bool Function TryPlayLayer2(String asActionId, Float afTargetDelta, String asDlgEvent, String asActionNotice = "", Int aiExpectedEpoch = -1)
	Return TryInteraction(asActionId, afTargetDelta, asDlgEvent, asActionNotice, aiExpectedEpoch, BeginInteraction(asActionId))
EndFunction

Bool Function TryInteraction(String asActionId, Float afTargetDelta, String asDlgEvent, String asActionNotice, Int aiExpectedEpoch, Int attempt)
	DPTController c = Ctrl()
	Actor dom = c.ContractDomRef
	Int myEpoch = c.SessionEpoch
	Int myAbort = _sceneAbortToken
	If (aiExpectedEpoch >= 0 && myEpoch != aiExpectedEpoch) || !dom || !PlayerRef
		Return LightReason(attempt, "session changed")
	EndIf

	If asActionId == "spank"
		If !c.UseSlapDaButt
			TraceAttempt(attempt, "Slap da Butt disabled in Playtime")
		ElseIf Game.GetModByName("ButtSlap.esp") == 255
			TraceAttempt(attempt, "ButtSlap.esp missing")
		ElseIf BSSNative.IsResisting() || BSSNative.IsBusyAction() || PlayerRef.IsInCombat() || (c.CLibs != None && c.CLibs.GetDevice(PlayerRef) != None)
			TraceAttempt(attempt, "Slap da Butt blocked by resist, busy, combat or furniture")
		Else
			_ButtSlap bs = Game.GetFormFromFile(0x00000D62, "ButtSlap.esp") as _ButtSlap
			If bs != None && bs.CriticalCheckPassed()
				DomSpeak(asDlgEvent, asActionNotice)
				If c.SessionEpoch != myEpoch || dom != c.ContractDomRef
					Return False
				EndIf
				PlayPlayerMoanOnly()
				bs.DoButtSlap(dom)
				If c.SessionEpoch != myEpoch
					Return False
				EndIf
				TraceAttempt(attempt, "Slap da Butt dispatched, no SexLab query")
				BSSNative.AddOrgasmProgress(afTargetDelta)
				Return True
			ElseIf bs == None
				TraceAttempt(attempt, "Slap da Butt quest unavailable")
			Else
				TraceAttempt(attempt, "Slap da Butt CriticalCheckPassed rejected controls, camera or sprint")
			EndIf
		EndIf
	EndIf

	If !c.SexLab || HasActiveOrPendingScene() || _sliceClosing
		Return LightReason(attempt, "API unavailable or scene busy")
	EndIf
	Int chance = c.Layer2SliceChance
	If chance <= 0
		Return LightReason(attempt, "chance disabled")
	EndIf
	Int roll = Utility.RandomInt(1, 100)
	If roll > chance
		Return LightReason(attempt, "chance=" + chance + " roll=" + roll)
	EndIf
	If _sliceCooldownRem > 0.0
		Return LightReason(attempt, "cooldown=" + _sliceCooldownRem)
	EndIf
	If PlayerRef.IsInCombat() || dom.IsInCombat() || BSSNative.IsBusyAction() || BSSNative.IsResisting() || (c.CLibs && c.CLibs.GetDevice(PlayerRef))
		Return LightReason(attempt, "combat, furniture or busy")
	EndIf
	If !c.SexLab.ActorLib.CanAnimate(PlayerRef) || !c.SexLab.ActorLib.CanAnimate(dom) || c.SexLab.IsActorActive(PlayerRef) || c.SexLab.IsActorActive(dom)
		Return LightReason(attempt, "actor unavailable")
	EndIf
	Bool isFF = dom.GetActorBase().GetSex() == 1
	If c.SexLab.GetGender(PlayerRef) != 1 || c.SexLab.GetGender(dom) != (isFF as Int)
		Return LightReason(attempt, "SexLab role mismatch")
	EndIf
	sslBaseAnimation[] anims = QuerySlice(asActionId, isFF, attempt)
	If anims.Length == 0
		Return False
	EndIf
	Int limit = c.GetConfig().GetAnimInt("anim." + asActionId + ".stages", 1)
	If limit < 1 || limit > 127
		Return LightReason(attempt, "invalid stage limit")
	EndIf
	If attempt > 0 && c.Libs != None
		TraceSliceGear(attempt, "player", PlayerRef, c.Libs)
		TraceSliceGear(attempt, "partner", dom, c.Libs)
	EndIf
	If myAbort != _sceneAbortToken || myEpoch != c.SessionEpoch || dom != c.ContractDomRef || HasActiveOrPendingScene() || _sliceClosing || _sliceCooldownRem > 0.0
		Return LightReason(attempt, "state changed during query")
	EndIf

	; Reserve before NewThread can yield. A hook suffix identifies this use of a pooled TID.
	_sliceActive = True
	_sliceGen += 1
	Int gen = _sliceGen
	String hook = "DPT_Slice_" + gen
	_sliceHook = hook
	_sliceAttempt = attempt
	_sliceDom = dom
	_sliceEpoch = myEpoch
	_sliceMaxStages = limit
	_sliceTargetDelta = afTargetDelta
	_sliceAppliedDelta = 0.0
	_sliceLine = asDlgEvent
	_sliceNotice = asActionNotice
	_sliceSpank = asActionId == "spank"
	_sliceStarted = False
	sslThreadModel model = c.SexLab.NewThread()
	If model == None
		FinishSlice(gen, "no thread model", False, False)
		Return False
	EndIf
	; Retain the original external event name alongside our per-attempt events.
	model.SetHook("DPT_Slice")
	model.SetHook(hook)
	If !SliceCurrent(gen)
		StopOwnedSlice(model, hook)
		FinishSlice(gen, "cancelled during allocation", False, False)
		Return False
	EndIf
	_slicePendingModel = model
	_sliceTid = model.tid
	RegisterAttempt(hook)
	If !SliceCurrent(gen) || !OwnsModel(model, hook)
		FinishSlice(gen, "cancelled before AddActor", True, False)
		Return False
	EndIf
	Int pPos = model.AddActor(PlayerRef, False)
	If pPos != 0 || !SliceCurrent(gen)
		FinishSlice(gen, "AddActor player failed or cancelled", True, False)
		Return False
	EndIf
	Int dPos = model.AddActor(dom, False)
	If dPos != 1 || !SliceCurrent(gen)
		FinishSlice(gen, "AddActor partner failed or cancelled", True, False)
		Return False
	EndIf

	anims = CompatiblePool(model, dom, anims, attempt, asActionId, isFF)
	If !SliceCurrent(gen) || !OwnsModel(model, hook)
		FinishSlice(gen, "cancelled during device check", True, False)
		Return False
	EndIf
	If anims.Length == 0
		FinishSlice(gen, "device filter excluded all candidates", True, False)
		Return LightReason(attempt, "no compatible animation before preparation")
	EndIf
	_sliceChoices = anims
	; SetAnimations retains its input by reference. Keep our allowlist independent.
	sslBaseAnimation[] submitted = sslUtility.AnimationArray(anims.Length)
	Int index = anims.Length
	While index > 0
		index -= 1
		submitted[index] = anims[index]
	EndWhile
	sslBaseAnimation first = anims[Utility.RandomInt(0, anims.Length - 1)]
	model.SetAnimations(submitted)
	; Both 1.63 and Utility Plus honor this preference only if it survives their filters.
	model.SetStartingAnimation(first)
	model.DisableLeadIn(True)
	model.DisableBedUse(True)
	model.DisableAllOrgasms(True)
	Bool[] noStrip = new Bool[33]
	model.SetStrip(PlayerRef, noStrip)
	model.SetStrip(dom, noStrip)
	If !SliceCurrent(gen) || !OwnsModel(model, hook)
		FinishSlice(gen, "lost ownership during setup", True, False)
		Return False
	EndIf
	c.SetSliceTimer(45.0)
	If !SliceCurrent(gen)
		FinishSlice(gen, "cancelled before StartThread", True, False)
		Return False
	EndIf
	BSSNative.SetOrgasmDeferred(True)
	sslThreadController thread = model.StartThread()
	If !SliceCurrent(gen)
		; A callback may already have owned the outcome, including light fallback.
		StopOwnedSlice(model, hook)
		Return True
	EndIf
	If thread == None
		Bool alreadyPresented = _sliceStarted
		FinishSlice(gen, "StartThread returned None", True, False)
		Return alreadyPresented
	EndIf
	_sliceThread = thread
	_slicePendingModel = None
	; Even an unanticipated substitution is already visible in Prepare.
	; Do not wait for actor preparation and AnimationStart to reject it.
	If !_sliceStarted && SliceCurrent(gen) && thread.Animation != None && !MatchesSlice(thread)
		If !_sliceStarted && SliceCurrent(gen)
			FinishSlice(gen, "selection changed in Prepare", True, True)
		EndIf
		Return True
	EndIf
	If !_sliceStarted && SliceCurrent(gen)
		If attempt > 0
			TraceAttempt(attempt, "pending tid=" + _sliceTid + " requested=" + first.Name + " approved=" + anims.Length)
			TraceSliceState(thread, attempt, "after StartThread")
		EndIf
	EndIf
	Return True
EndFunction

Bool Function SliceCurrent(Int gen)
	DPTController c = Ctrl()
	Return _sliceEpoch == c.SessionEpoch && _sliceDom == c.ContractDomRef && gen == _sliceGen && _sliceActive && !_sliceClosing
EndFunction

Bool Function OwnsModel(sslThreadModel model, String hook)
	Return model && hook != "" && model.GetHooks().Find(hook) >= 0
EndFunction

Function StopOwnedSlice(sslThreadModel model, String hook)
	If !OwnsModel(model, hook)
		Return
	EndIf
	String stateName = model.GetState()
	If stateName == "Making"
		; Same alias cleanup as SexLab's own unstarted model timeout.
		model.Initialize()
	ElseIf stateName != "Unlocked" && stateName != "Frozen" && stateName != "Ending"
		sslThreadController thread = model as sslThreadController
		If thread
			thread.EndAnimation(True)
		EndIf
	EndIf
EndFunction

; Both 1.63 and Utility Plus send named events with the TID string and thread sender.
; Generic Hook events alone cannot distinguish a late callback on a reused controller.
Function RegisterAttempt(String hook)
	RegisterForModEvent("AnimationStart_" + hook, "OnSliceStart")
	RegisterForModEvent("StageEnd_" + hook, "OnSliceStageEnd")
	RegisterForModEvent("AnimationEnd_" + hook, "OnSliceEnd")
EndFunction

Bool Function SliceEvent(Int gen, String eventName, String kind, String tidText, Form sender)
	Return SliceCurrent(gen) && eventName == kind + "_" + _sliceHook && tidText == (_sliceTid as String) && sender && (sender == _slicePendingModel || sender == _sliceThread)
EndFunction

Function TraceSliceGear(Int attempt, String role, Actor who, zadLibs libs)
	TraceAttempt(attempt, role + " heavy=" + who.WornHasKeyword(libs.zad_DeviousHeavyBondage) + " gag=" + who.WornHasKeyword(libs.zad_DeviousGag) + " belt=" + who.WornHasKeyword(libs.zad_DeviousBelt) + " suit=" + who.WornHasKeyword(libs.zad_DeviousSuit) + " plug=" + who.WornHasKeyword(libs.zad_DeviousPlugVaginal) + " permitV=" + who.WornHasKeyword(libs.zad_PermitVaginal))
EndFunction

Function TraceSliceState(sslThreadController thread, Int attempt, String reason)
	If attempt <= 0
		Return
	EndIf
	If thread == None
		TraceAttempt(attempt, reason + " controller missing")
		Return
	EndIf
	sslBaseAnimation selected = thread.Animation
	String title = "<none>"
	Int approved = -1
	If selected != None
		title = selected.Name
		approved = _sliceChoices.Find(selected)
	EndIf
	TraceAttempt(attempt, reason + " tid=" + thread.tid + " state=" + thread.GetState() + " actual=" + title + " index=" + approved + " player=" + thread.GetPosition(PlayerRef) + " partner=" + thread.GetPosition(_sliceDom) + " lead=" + thread.LeadIn + " primary=" + thread.GetAnimations().Length + " forced=" + thread.GetForcedAnimations().Length + " tags=" + PapyrusUtil.StringJoin(thread.GetTags()))
EndFunction

Bool Function MatchesSlice(sslThreadController thread)
	If thread == None || !OwnsModel(thread, _sliceHook)
		TraceAttempt(_sliceAttempt, "missing controller or lost attempt hook")
		Return False
	EndIf
	sslBaseAnimation selected = thread.Animation
	If selected == None
		TraceSliceState(thread, _sliceAttempt, "missing animation")
		Return False
	EndIf
	If _sliceHook != "DPT_Slice" && _sliceChoices.Find(selected) < 0
		TraceSliceState(thread, _sliceAttempt, "outside approved list")
		Return False
	EndIf
	If thread.GetPosition(PlayerRef) != 0 || thread.GetPosition(_sliceDom) != 1
		TraceSliceState(thread, _sliceAttempt, "unexpected positions")
		Return False
	EndIf
	Return True
EndFunction

Event OnSliceStart(String eventName, String tidText, Float number, Form sender)
	Int gen = _sliceGen
	If _sliceStarted || !SliceEvent(gen, eventName, "AnimationStart", tidText, sender)
		Return
	EndIf
	; The event sender is a Form. Use the typed StartThread result, including
	; controller #0. Only a synchronous callback can precede that result.
	sslThreadController thread = _sliceThread
	If thread == None
		thread = _slicePendingModel as sslThreadController
	EndIf
	If thread != None && thread == sender && OwnsModel(thread, _sliceHook) && thread.Animation == None
		; Only tolerate an unpublished selection, never a different animation.
		TraceAttempt(_sliceAttempt, "selection pending at AnimationStart, rechecking once")
		Utility.Wait(0.1)
	EndIf
	If _sliceStarted || !SliceEvent(gen, eventName, "AnimationStart", tidText, sender)
		Return
	EndIf
	If thread == None || thread != sender
		FinishSlice(gen, "controller does not match sender", True, True)
		Return
	EndIf
	If !MatchesSlice(thread)
		If !_sliceStarted
			FinishSlice(gen, "start validation failed", True, True)
		EndIf
		Return
	EndIf
	DPTController c = Ctrl()
	c.FlushElapsedTime()
	If !SliceCurrent(gen) || _sliceStarted
		Return
	EndIf
	_sliceStarted = True
	_sliceThread = thread
	_sliceCooldownRem = 60.0
	c.SetSliceTimer(1.0)
	If _sliceAttempt > 0
		TraceAttempt(_sliceAttempt, "start tid=" + _sliceTid + " animation=" + thread.Animation.Name + " player=" + thread.GetPosition(PlayerRef) + " partner=" + thread.GetPosition(_sliceDom) + " stages=" + thread.Animation.StageCount + " limit=" + _sliceMaxStages)
	EndIf
	If SliceCurrent(gen)
		DomSpeak(_sliceLine, _sliceNotice)
	EndIf
EndEvent

Function TickSlice()
	Int gen = _sliceGen
	If !_sliceActive || _sliceClosing
		Return
	EndIf
	DPTController c = Ctrl()
	If !SliceCurrent(gen)
		FinishSlice(gen, "session changed", True, False)
		Return
	EndIf
	If !_sliceStarted
		FinishSlice(gen, "start timeout", True, True)
		Return
	EndIf
	If _sliceEnding
		FinishSlice(gen, "end callback timeout", True, False)
		Return
	EndIf
	If !CheckSliceStage(gen, _sliceThread)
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
		If step > 0.0 && SliceCurrent(gen) && !_sliceEnding
			BSSNative.AddOrgasmProgress(step)
			_sliceAppliedDelta += step
		EndIf
	EndIf
	If SliceCurrent(gen) && !_sliceEnding
		c.SetSliceTimer(1.0)
	EndIf
EndFunction

Event OnSliceStageEnd(String eventName, String tidText, Float number, Form sender)
	Int gen = _sliceGen
	If !_sliceStarted || !SliceEvent(gen, eventName, "StageEnd", tidText, sender)
		Return
	EndIf
	CheckSliceStage(gen, _sliceThread)
EndEvent

Bool Function CheckSliceStage(Int gen, sslThreadController thread)
	If _sliceEnding
		Return False
	EndIf
	If !MatchesSlice(thread)
		FinishSlice(gen, "scene changed or lost", True, False)
		Return False
	EndIf
	; SexLab assigns the incoming stage before emitting StageEnd for the previous one.
	If thread.Stage > _sliceMaxStages || thread.Stage >= thread.Animation.StageCount
		If SliceCurrent(gen) && !_sliceEnding
			; Keep the scene lock until SexLab releases both actors. Allow its 60s reset timeout.
			_sliceEnding = True
			Ctrl().SetSliceTimer(65.0)
			TraceAttempt(_sliceAttempt, "stage limit, waiting for AnimationEnd")
			If SliceCurrent(gen) && OwnsModel(thread, _sliceHook)
				thread.EndAnimation(False)
			EndIf
		EndIf
		Return False
	EndIf
	Return SliceCurrent(gen)
EndFunction

Event OnSliceEnd(String eventName, String tidText, Float number, Form sender)
	Int gen = _sliceGen
	If SliceEvent(gen, eventName, "AnimationEnd", tidText, sender)
		FinishSlice(gen, "end callback", False, True)
	EndIf
EndEvent

; A stage flag alone is insufficient. Both supported SexLab implementations
; resolve automatic equipment only on a male position. Check both slots.
Bool Function FemalePairOnly(sslBaseAnimation item)
	Return item && item.PositionCount == 2 && item.FemalePosition(0) && item.FemalePosition(1)
EndFunction

sslBaseAnimation[] Function RewardPairs(sslBaseAnimation[] raw)
	sslBaseAnimation[] result = sslUtility.AnimationArray(raw.Length)
	Int count = 0
	Int i = 0
	While i < raw.Length
		If FemalePairOnly(raw[i])
			result[count] = raw[i]
			count += 1
		EndIf
		i += 1
	EndWhile
	If count == raw.Length
		Return result
	EndIf
	Return TrimPool(result, count)
EndFunction

sslBaseAnimation[] Function RewardAnimations(String required, String optional, String suppress, Bool strictFF, Int attempt)
	If !strictFF || required == ""
		Return QueryStrictAnimations(required, optional, suppress, False)
	EndIf
	DPTController c = Ctrl()
	; When DD blocks oral contact it can replace the entire preferred pool.
	; Ask the installed quest so permitted gags still work.
	If c.Libs && c.Libs.Config && c.Libs.Config.useAnimFilter
		Quest owner = c.Libs
		zadBQ00 deviceFilter = owner as zadBQ00
		If deviceFilter && (deviceFilter.IsBlockedOral(PlayerRef) || deviceFilter.IsBlockedOral(c.ContractDomRef))
			suppress += ",Oral,Blowjob,Cunnilingus,Kissing"
			TraceAttempt(attempt, "reward DD oral restriction")
		EndIf
	EndIf
	sslBaseAnimation[] pool
	If optional != ""
		pool = RewardPairs(c.SexLab.GetAnimationsByTags(2, required + "," + optional, suppress, True))
		If pool.Length > 0
			Return pool
		EndIf
	EndIf
	Return RewardPairs(c.SexLab.GetAnimationsByTags(2, required, suppress, True))
EndFunction

; Check only our own player reward. A device filter can change the selection
; after StartThread. Never force a list or remove anything from actor inventory.
Function CheckRewardSelection(Int aiTid, String source)
	Int gen = _rewardGen
	DPTController c = Ctrl()
	If _rewardStopping || aiTid < 0 || aiTid != _rewardTid || _rewardEpoch != c.SessionEpoch || !c.ContractDomRef || c.AllowStraponFF || c.ContractDomRef.GetActorBase().GetSex() != 1
		Return
	EndIf
	sslThreadController thread = _rewardThread
	If thread == None
		thread = _rewardPendingModel as sslThreadController
	EndIf
	If !thread || thread.tid != aiTid || !OwnsModel(thread, "DPT_Scene") || thread.GetPosition(PlayerRef) < 0 || thread.GetPosition(c.ContractDomRef) < 0
		Return
	EndIf
	sslBaseAnimation selected = thread.Animation
	If !selected
		Return
	EndIf
	Bool valid = FemalePairOnly(selected) && !selected.HasOneTag(PapyrusUtil.StringSplit(StrapTags()))
	If _rewardAttempt > 0
		TraceAttempt(_rewardAttempt, source + " tid=" + aiTid + " actual=" + selected.Name + " FFsafe=" + valid + " equipped=" + thread.IsUsingStrapon(c.ContractDomRef))
	EndIf
	If valid || _rewardStopping || gen != _rewardGen || aiTid != _rewardTid || _rewardEpoch != c.SessionEpoch || c.AllowStraponFF
		Return
	EndIf
	If (thread == _rewardThread || thread == _rewardPendingModel) && OwnsModel(thread, "DPT_Scene") && thread.Animation == selected && !_rewardStopping
		_rewardStopping = True
		TraceAttempt(_rewardAttempt, "ending incompatible FF replacement")
		thread.EndAnimation(True)
	EndIf
EndFunction

Event OnRewardSelection(Int aiTid, Bool abHasPlayer)
	If abHasPlayer
		CheckRewardSelection(aiTid, "reward change/stage")
	EndIf
EndEvent

Event OnOtherSceneStart(Int aiTid, Bool abHasPlayer)
	DPTController c = Ctrl()
	Bool validReward = (_rewardTid == aiTid && _rewardEpoch == c.SessionEpoch)
	If validReward && abHasPlayer
		CheckRewardSelection(aiTid, "reward start")
	ElseIf abHasPlayer && aiTid >= 0 && c.SexLab != None
		; A cancelled preparation may still emit its start. Do not end a
		; recycled thread that no longer carries the Playtime reward hook.
		sslThreadController stale = c.SexLab.GetController(aiTid)
		If stale && OwnsModel(stale, "DPT_Scene") && (_rewardTid != aiTid || _rewardEpoch != c.SessionEpoch)
			stale.EndAnimation(False)
		EndIf
	EndIf
EndEvent

Bool Function RewardSceneActive()
	Return _rewardTid >= 0 || _rewardPendingModel != None || _rewardThread != None
EndFunction

Event OnOtherSceneEnd(Int aiTid, Bool abHasPlayer)
	If aiTid >= 0 && aiTid == _rewardTid
		_rewardThread = None
		_rewardTid = -1
		_rewardEpoch = -1
		_rewardAttempt = 0
		_rewardStopping = False
		; Permission settles in the Director after late orgasm callbacks.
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
	_sceneAbortToken += 1
	_rewardGen += 1
	_serveActive = False
	FinishSlice(_sliceGen, "abort", True, False)
	TerminateThreadOrModel(_rewardThread, _rewardPendingModel, _rewardTid)
	_rewardPendingModel = None
	_rewardThread = None
	_rewardTid = -1
	_rewardEpoch = -1
EndFunction

Function FinishSlice(Int gen, String reason, Bool stop, Bool fallback)
	If gen != _sliceGen || !_sliceActive || _sliceClosing
		Return
	EndIf
	_sliceClosing = True
	Bool react = fallback && !_sliceStarted
	Int epoch = _sliceEpoch
	Actor dom = _sliceDom
	String line = _sliceLine
	String notice = _sliceNotice
	Bool spank = _sliceSpank
	Float delta = _sliceTargetDelta
	String hook = _sliceHook
	Int attempt = _sliceAttempt
	DPTController c = Ctrl()
	c.ClearSliceTimer()
	If hook != ""
		UnregisterForModEvent("AnimationStart_" + hook)
		UnregisterForModEvent("StageEnd_" + hook)
		UnregisterForModEvent("AnimationEnd_" + hook)
	EndIf
	If stop
		If _sliceThread
			StopOwnedSlice(_sliceThread, hook)
		Else
			StopOwnedSlice(_slicePendingModel, hook)
		EndIf
	EndIf
	If attempt > 0
		TraceAttempt(attempt, "finish=" + reason + " started=" + _sliceStarted + " cooldown=" + _sliceCooldownRem)
	EndIf
	_sliceStarted = False
	_sliceEnding = False
	_sliceTid = -1
	_sliceEpoch = -1
	_slicePendingModel = None
	_sliceThread = None
	_sliceDom = None
	_sliceHook = ""
	_sliceChoices = None
	_sliceAttempt = 0
	_sliceLine = ""
	_sliceNotice = ""
	_sliceTargetDelta = 0.0
	_sliceAppliedDelta = 0.0
	BSSNative.ClearExternalStimulation("dpt_sl")
	BSSNative.SetOrgasmDeferred(False)
	_sliceActive = False
	_sliceClosing = False
	; Synchronous failures return False to the executor. Only asynchronous failures
	; need to present here. The executor already accounted for zone effects.
	If react && epoch == c.SessionEpoch && dom == c.ContractDomRef && gen == _sliceGen
		TraceAttempt(attempt, "light: asynchronous start failed")
		PresentLayer1Event(line, notice, spank)
		If epoch == c.SessionEpoch && dom == c.ContractDomRef && gen == _sliceGen
			BSSNative.AddOrgasmProgress(delta)
		EndIf
	EndIf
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

	Int attempt = BeginInteraction("reward")
	Int myAbort = _sceneAbortToken
	Actor partner = c.ContractDomRef
	Bool strictFF = isFF && !c.AllowStraponFF
	sslBaseAnimation[] anims = RewardAnimations(reqTags, optTags, suppress, strictFF, attempt)
	If attempt > 0
		TraceAttempt(attempt, "reward strictFF=" + strictFF + " eligible=" + anims.Length)
	EndIf
	If myAbort != _sceneAbortToken || myEpoch != c.SessionEpoch || partner != c.ContractDomRef || _rewardPendingModel || _rewardThread
		Return False
	EndIf
	If anims.Length == 0 || anims[0] == None
		Return False
	EndIf
	RegisterSliceHooks()
	sslThreadModel model = c.SexLab.NewThread()
	If model == None
		Return False
	EndIf
	_rewardGen += 1
	Int myGen = _rewardGen
	_rewardAttempt = attempt
	_rewardStopping = False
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

	model.SetHook("DPT_Scene")
	If strictFF
		anims = CompatiblePool(model, partner, anims, attempt)
		If anims.Length == 0 && optTags != "" && myGen == _rewardGen && myAbort == _sceneAbortToken && myEpoch == c.SessionEpoch
			; Optional tags may have hidden a compatible required-only entry.
			anims = RewardAnimations(reqTags, "", suppress, True, attempt)
			anims = CompatiblePool(model, partner, anims, attempt)
		EndIf
		If myGen != _rewardGen || myAbort != _sceneAbortToken || _rewardPendingModel != model
			Return False
		EndIf
		If anims.Length == 0 || myEpoch != c.SessionEpoch || partner != c.ContractDomRef
			TraceAttempt(attempt, "reward unavailable before preparation")
			StopOwnedSlice(model, "DPT_Scene")
			If myGen == _rewardGen
				_rewardPendingModel = None
				_rewardTid = -1
				_rewardEpoch = -1
			EndIf
			Return False
		EndIf
	EndIf
	model.SetAnimations(anims)
	model.DisableLeadIn(True)
	Bool[] noStrip = new Bool[33]
	model.SetStrip(PlayerRef, noStrip)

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
	If _rewardTid < 0
		; End callback arrived before StartThread returned.
		Return True
	EndIf
	_rewardThread = thread
	_rewardTid = thread.tid
	CheckRewardSelection(_rewardTid, "reward prepared")
	Return True
EndFunction
