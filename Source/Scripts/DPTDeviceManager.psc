Scriptname DPTDeviceManager extends Quest

Actor Property PlayerRef Auto

; --- Applied Devices Bookkeeping (fixes R04, R07, #02 in-flight reservation, #11 full-ledger guard) ---
; _appliedSource: 0 = PlayerOwned (never destroy), 1 = FromDom (return to _appliedOwnerDom), 2 = ModSpawned (destroy on unlock)
; _appliedState:  0 = Empty, 1 = Locked, 2 = UnlockedPendingReturn, 3 = PendingEquip
Armor[] _appliedDevices
Int[] _appliedSource
Actor[] _appliedOwnerDom
Int[] _appliedState
Int _appliedCount = 0

; --- Cached Follower Inventory DD items (SKSE GetContainerForms) ---
Armor[] _domDDCache
Int _domDDCacheCount = 0

; --- Lola-style Stripped Non-DD Outfit ---
Armor[] _strippedArmor
Int _strippedCount = 0

; --- Opening Outfit Summary Cache ---
String _lastOutfitSummary = ""

String Function GetLastOutfitSummary()
	Return _lastOutfitSummary
EndFunction

; --- Punishment Swap Backups (fixes R08: verified & retryable restoration + persistent lifted outer layers) ---
Armor _pendingRelockBelt = None
Armor _pendingRelockBra = None

Bool _denialSwapActive = False
Armor _savedDenialPlug = None
Armor _appliedDenialPlug = None
Bool _denialPlugWasModSpawned = False

Bool _overloadSwapActive = False
Armor[] _savedOverloadToys
Armor[] _appliedOverloadToys
Bool[] _overloadWasModSpawned

; --- Escape Wager Vibrator Swap Backups (only Plug/Piercing slots ever swapped; restored cleanly!) ---
Bool _wagerSwapActive = False
Armor[] _wagerSavedToys
Armor[] _wagerAppliedToys
Bool[] _wagerWasModSpawned

; --- Contraption Tracking & Escape Lock Restoration (fixes R14) ---
ObjectReference _activeContraption = None
Bool _isTempContraption = False
Bool _contraptionEscapeSaved = False
Float _origBaseEscape = 0.0
Float _origLockPickEscape = 0.0
Float _origBreakEscape = 0.0
Bool _origDisableManip = False

; --- Cached DD Lockpick Safe (Devious Devices - Integration.esm 0x031C7C: holds player lockpicks while Heavy/Mittens worn) ---
ObjectReference _ddLockpickSafe = None

; --- Internal Unlock Guard (per-device consumable tokens + age-validated contraption wildcard; cleared on reload!) ---
Armor[] _unlockTokDev
Bool[] _unlockTokActive
Float[] _unlockTokStart
Bool _wildcardActive = False
Float _wildcardStartReal = 0.0
Float _wildcardDur = 0.0

DPTController Function Ctrl()
	Return (Self as Quest) as DPTController
EndFunction

; Fixes R04: check EVERY array independently and safely migrate pre-v2 saves!
Function EnsureArrays()
	If _appliedDevices.Length != 24
		_appliedDevices = new Armor[24]
	EndIf
	If _appliedSource.Length != 24
		; Legacy save upgrade: default unknown provenance to 0 (PlayerOwned = preserve, NEVER destroy!)
		_appliedSource = new Int[24]
	EndIf
	If _appliedOwnerDom.Length != 24
		_appliedOwnerDom = new Actor[24]
	EndIf
	If _appliedState.Length != 24
		_appliedState = new Int[24]
		Int i = 0
		While i < _appliedCount && i < 24
			If _appliedDevices[i] != None
				_appliedState[i] = 1
			EndIf
			i += 1
		EndWhile
	EndIf
	If _domDDCache.Length != 32
		_domDDCache = new Armor[32]
	EndIf
	If _strippedArmor.Length != 8
		_strippedArmor = new Armor[8]
	EndIf
	If _savedOverloadToys.Length != 4
		_savedOverloadToys = new Armor[4]
	EndIf
	If _appliedOverloadToys.Length != 4
		_appliedOverloadToys = new Armor[4]
	EndIf
	If _overloadWasModSpawned.Length != 4
		_overloadWasModSpawned = new Bool[4]
	EndIf
	If _wagerSavedToys.Length != 4
		_wagerSavedToys = new Armor[4]
	EndIf
	If _wagerAppliedToys.Length != 4
		_wagerAppliedToys = new Armor[4]
	EndIf
	If _wagerWasModSpawned.Length != 4
		_wagerWasModSpawned = new Bool[4]
	EndIf
	If _unlockTokDev.Length != 12
		_unlockTokDev = new Armor[12]
	EndIf
	If _unlockTokActive.Length != 12
		_unlockTokActive = new Bool[12]
	EndIf
	If _unlockTokStart.Length != 12
		_unlockTokStart = new Float[12]
	EndIf
EndFunction

Function ResetEphemeralUnlockTokens()
	EnsureArrays()
	Int i = 0
	While i < 12
		_unlockTokDev[i] = None
		_unlockTokActive[i] = False
		_unlockTokStart[i] = 0.0
		i += 1
	EndWhile
	_wildcardActive = False
	_wildcardStartReal = 0.0
	_wildcardDur = 0.0
EndFunction

Int Function BeginInternalUnlock(Armor akDev = None)
	EnsureArrays()
	If akDev == None
		Return -1
	EndIf
	Float now = Utility.GetCurrentRealTime()
	Int slot = -1
	Int oldestSlot = 0
	Float oldestTime = 999999999.0
	Int i = 0
	While i < 12
		; Purge expired inactive slots while scanning
		If _unlockTokDev[i] != None && !_unlockTokActive[i]
			Float age = now - _unlockTokStart[i]
			If age < 0.0 || age > 4.0
				_unlockTokDev[i] = None
				_unlockTokStart[i] = 0.0
			EndIf
		EndIf
		If _unlockTokDev[i] == akDev
			slot = i
			i = 12
		ElseIf slot < 0 && _unlockTokDev[i] == None
			slot = i
		ElseIf !_unlockTokActive[i] && _unlockTokStart[i] < oldestTime
			oldestTime = _unlockTokStart[i]
			oldestSlot = i
		EndIf
		i += 1
	EndWhile
	If slot < 0
		slot = oldestSlot
	EndIf
	_unlockTokDev[slot] = akDev
	_unlockTokActive[slot] = True
	_unlockTokStart[slot] = now
	Return slot
EndFunction

Function EndInternalUnlock(Int aiSlot)
	EnsureArrays()
	If aiSlot < 0 || aiSlot >= 12
		Return
	EndIf
	; If the matching DDI_DeviceRemoved already arrived & consumed this slot while in-flight, keep it cleared!
	If _unlockTokDev[aiSlot] != None
		_unlockTokActive[aiSlot] = False
		_unlockTokStart[aiSlot] = Utility.GetCurrentRealTime()
	EndIf
EndFunction

Bool Function IsInternalDeviceRemoval(Armor akDev)
	EnsureArrays()
	Float now = Utility.GetCurrentRealTime()
	If akDev != None
		Int i = 0
		While i < 12
			If _unlockTokDev[i] == akDev
				If _unlockTokActive[i]
					; Consume token on match so a subsequent genuine removal of the same item is never exempted
					_unlockTokDev[i] = None
					_unlockTokActive[i] = False
					_unlockTokStart[i] = 0.0
					Return True
				EndIf
				Float age = now - _unlockTokStart[i]
				_unlockTokDev[i] = None
				_unlockTokActive[i] = False
				_unlockTokStart[i] = 0.0
				If age >= 0.0 && age <= 4.0
					Return True
				EndIf
			EndIf
			i += 1
		EndWhile
	EndIf
	; Wildcard window is used ONLY for DD Contraption release where temporary chain form is unknown
	If _wildcardActive
		Float wAge = now - _wildcardStartReal
		If wAge >= 0.0 && wAge <= _wildcardDur
			Return True
		EndIf
		_wildcardActive = False
		_wildcardStartReal = 0.0
		_wildcardDur = 0.0
	EndIf
	Return False
EndFunction

Bool Function SafeUnlockDevice(Armor akInv, Armor akRend, Keyword akKw, Bool abDestroy, Bool abGenericOnly = False)
	zadLibs libs = Ctrl().Libs
	If libs == None || akInv == None || PlayerRef == None
		Return False
	EndIf
	Int tokSlot = BeginInternalUnlock(akInv)
	Bool ok = libs.UnlockDevice(PlayerRef, akInv, akRend, akKw, abDestroy, abGenericOnly)
	EndInternalUnlock(tokSlot)
	Return ok
EndFunction

; --- Exact + Fuzzy DD Worn Lookup (handles multi-keyword Bondage Mittens / Chastity Harness / Chastity Corset!) ---
Armor Function GetWornDeviceAny(Keyword akSlotKw)
	zadLibs libs = Ctrl().Libs
	If libs == None || akSlotKw == None || PlayerRef == None
		Return None
	EndIf
	Armor dev = libs.GetWornDevice(PlayerRef, akSlotKw)
	If dev != None
		Return dev
	EndIf
	Return libs.GetWornDeviceFuzzyMatch(PlayerRef, akSlotKw)
EndFunction

; --- Effective Lockpick Count (includes lockpicks temporarily confiscated by DD into TheSafe 0x031C7C!) ---
Int Function GetEffectiveLockpickCount()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || libs.Lockpick == None || PlayerRef == None
		Return 0
	EndIf
	Int total = PlayerRef.GetItemCount(libs.Lockpick)
	If _ddLockpickSafe == None
		_ddLockpickSafe = Game.GetFormFromFile(0x031C7C, "Devious Devices - Integration.esm") as ObjectReference
	EndIf
	If _ddLockpickSafe != None
		total += _ddLockpickSafe.GetItemCount(libs.Lockpick)
	EndIf
	Return total
EndFunction

; --- Fixes R07: Accurate DD Worn Check (handles duplicate copies where IsEquipped(invDevice) is False!) ---
Bool Function IsDeviceActuallyWorn(Armor akInvDev, Keyword akSlotKw = None)
	If akInvDev == None || PlayerRef == None
		Return False
	EndIf
	; 1. Check actual rendered device first (immune to Skyrim duplicate inventory copy quirk!)
	Armor rend = zadNativeFunctions.GetRenderDevice(akInvDev)
	If rend != None && PlayerRef.IsEquipped(rend)
		Return True
	EndIf
	; 2. Check DD's stored/worn device on the slot keyword (exact + fuzzy)
	DPTController c = Ctrl()
	If c.Libs != None
		Keyword kw = akSlotKw
		If kw == None
			kw = zadNativeFunctions.GetPropertyForm(akInvDev, "zad_DeviousDevice") as Keyword
		EndIf
		If kw != None
			Armor wornSlot = GetWornDeviceAny(kw)
			If wornSlot == akInvDev
				Return True
			EndIf
		EndIf
	EndIf
	; 3. Direct inventory fallback
	Return PlayerRef.IsEquipped(akInvDev)
EndFunction

; --- Fixes R15 & #09: Verify an actual executable escape path (direct plug removal, struggle, lockpick, or cut) ---
Bool Function IsDeviceEscapable(Armor akDev)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If akDev == None || libs == None || PlayerRef == None
		Return False
	EndIf
	Armor rend = zadNativeFunctions.GetRenderDevice(akDev)
	If DeviceHasKW(akDev, rend, libs.zad_QuestItem) || DeviceHasKW(akDev, rend, libs.zad_BlockGeneric) || DeviceHasKW(akDev, rend, libs.zad_EffectEdgeOnly)
		Return False
	EndIf

	Keyword primaryKw = zadNativeFunctions.GetPropertyForm(akDev, "zad_DeviousDevice", None) as Keyword
	Bool isHeavySelf = (primaryKw == libs.zad_DeviousHeavyBondage) || DeviceHasKW(akDev, rend, libs.zad_DeviousHeavyBondage)
	Bool handsBound = PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage) && !isHeavySelf

	; 1. Direct plug removal via DD's RemovePlugNoLock() (standard DD plugs carry slot KW on primaryKw/render armor!)
	Bool isVagPlug = (primaryKw == libs.zad_DeviousPlugVaginal) || DeviceHasKW(akDev, rend, libs.zad_DeviousPlugVaginal)
	Bool isAnalPlug = (primaryKw == libs.zad_DeviousPlugAnal) || DeviceHasKW(akDev, rend, libs.zad_DeviousPlugAnal)
	If (isVagPlug || isAnalPlug) && zadNativeFunctions.GetPropertyForm(akDev, "deviceKey", None) == None
		If !handsBound && !IsChannelBlockedByBelt(isAnalPlug)
			Return True
		EndIf
	EndIf

	; 2. Struggle escape (BaseEscapeChance > 0)
	Float baseEsc = zadNativeFunctions.GetPropertyFloat(akDev, "BaseEscapeChance", 0.0)
	If baseEsc > 0.0 && !handsBound
		Return True
	EndIf

	; 3. Lockpick escape (matches Devious Mechanics BSSCanStillPick + accounts for DD's TheSafe confiscation!)
	Bool manipBlocked = zadNativeFunctions.GetPropertyBool(akDev, "DisableLockManipulation", False)
	Float pickEsc = zadNativeFunctions.GetPropertyFloat(akDev, "LockPickEscapeChance", 0.0)
	Bool allowPick = zadNativeFunctions.GetPropertyBool(akDev, "AllowLockPick", True)
	If !manipBlocked && pickEsc > 0.0 && allowPick && !handsBound && GetEffectiveLockpickCount() > 0
		Return True
	EndIf

	; 4. Cut/struggle fallback escape (CutDeviceEscapeChance > 0 when hands free)
	Float cutEsc = zadNativeFunctions.GetPropertyFloat(akDev, "CutDeviceEscapeChance", 0.0)
	If cutEsc > 0.0 && !handsBound
		Return True
	EndIf

	Return False
EndFunction

Int Function GetAppliedCount()
	EnsureArrays()
	Int n = 0
	Int i = 0
	While i < _appliedCount
		If _appliedDevices[i] != None && _appliedState[i] == 1
			n += 1
		EndIf
		i += 1
	EndWhile
	Return n
EndFunction

Bool Function IsAppliedDevice(Armor akDev)
	EnsureArrays()
	If akDev == None
		Return False
	EndIf
	Int i = 0
	While i < _appliedCount
		If _appliedDevices[i] == akDev && (_appliedState[i] == 1 || _appliedState[i] == 3)
			Return True
		EndIf
		i += 1
	EndWhile
	Return False
EndFunction

; --- Fixes #02 & #11: Pre-reserve a ledger slot BEFORE moving/locking; returns -1 if ledger is full or duplicate ---
Int Function ReserveAppliedSlot(Armor akDev, Int aiSource, Actor akOwnerDom)
	EnsureArrays()
	If akDev == None || IsAppliedDevice(akDev)
		Return -1
	EndIf
	Int slot = -1
	Int i = 0
	While i < _appliedCount
		If _appliedDevices[i] == None || _appliedState[i] == 0
			slot = i
			i = _appliedCount
		EndIf
		i += 1
	EndWhile
	If slot < 0
		If _appliedCount >= 24
			Return -1
		EndIf
		slot = _appliedCount
		_appliedCount += 1
	EndIf
	_appliedDevices[slot] = akDev
	_appliedSource[slot] = aiSource
	_appliedOwnerDom[slot] = akOwnerDom
	_appliedState[slot] = 3 ; PendingEquip
	Return slot
EndFunction

Bool Function RecordApplied(Armor akDev, Int aiSource, Actor akOwnerDom)
	Int slot = ReserveAppliedSlot(akDev, aiSource, akOwnerDom)
	If slot < 0
		Return False
	EndIf
	_appliedState[slot] = 1
	Return True
EndFunction

Function ClearSlot(Int aiSlot)
	_appliedDevices[aiSlot] = None
	_appliedSource[aiSlot] = 0
	_appliedOwnerDom[aiSlot] = None
	_appliedState[aiSlot] = 0
EndFunction

Function CacheDomInventory(Actor akDom)
	EnsureArrays()
	_domDDCacheCount = 0
	DPTController c = Ctrl()
	If akDom == None || c.Libs == None
		Return
	EndIf
	Form[] items = akDom.GetContainerForms()
	Int i = 0
	While i < items.Length && _domDDCacheCount < 32
		Armor a = items[i] as Armor
		If a != None && a.HasKeyword(c.Libs.zad_InventoryDevice) && !a.HasKeyword(c.Libs.zad_QuestItem) && !a.HasKeyword(c.Libs.zad_EffectEdgeOnly)
			_domDDCache[_domDDCacheCount] = a
			_domDDCacheCount += 1
		EndIf
		i += 1
	EndWhile
EndFunction

; --- Multi-Keyword Inspection Helpers (checks BOTH inventory armor & render armor!) ---
Bool Function DeviceHasKW(Armor akInv, Armor akRend, Keyword akKw)
	If akKw == None
		Return False
	EndIf
	If akInv != None && akInv.HasKeyword(akKw)
		Return True
	EndIf
	If akRend != None && akRend.HasKeyword(akKw)
		Return True
	EndIf
	Return False
EndFunction

Bool Function DeviceIsChastity(Armor akInv, Armor akRend)
	zadLibs libs = Ctrl().Libs
	If libs == None
		Return False
	EndIf
	Return DeviceHasKW(akInv, akRend, libs.zad_DeviousBelt) || DeviceHasKW(akInv, akRend, libs.zad_DeviousBra)
EndFunction

Bool Function DeviceIsHeavy(Armor akInv, Armor akRend)
	zadLibs libs = Ctrl().Libs
	If libs == None
		Return False
	EndIf
	Return DeviceHasKW(akInv, akRend, libs.zad_DeviousHeavyBondage) || DeviceHasKW(akInv, akRend, libs.zad_DeviousArmbinder) || DeviceHasKW(akInv, akRend, libs.zad_DeviousArmbinderElbow) || DeviceHasKW(akInv, akRend, libs.zad_DeviousStraitJacket) || DeviceHasKW(akInv, akRend, libs.zad_DeviousYoke) || DeviceHasKW(akInv, akRend, libs.zad_DeviousYokeBB) || DeviceHasKW(akInv, akRend, libs.zad_DeviousElbowTie) || DeviceHasKW(akInv, akRend, libs.zad_DeviousCuffsFront) || DeviceHasKW(akInv, akRend, libs.zad_DeviousPetSuit) || DeviceHasKW(akInv, akRend, libs.zad_DeviousHobbleSkirt) || DeviceHasKW(akInv, akRend, libs.zad_DeviousBondageMittens) || DeviceHasKW(akInv, akRend, libs.zad_DeviousAnkleShackles)
EndFunction

Bool Function DeviceIsSensory(Armor akInv, Armor akRend)
	zadLibs libs = Ctrl().Libs
	If libs == None
		Return False
	EndIf
	Return DeviceHasKW(akInv, akRend, libs.zad_DeviousGag) || DeviceHasKW(akInv, akRend, libs.zad_DeviousBlindfold) || DeviceHasKW(akInv, akRend, libs.zad_DeviousHood)
EndFunction

Bool Function DeviceOverlapsWorn(Armor akInv, Armor akRend)
	zadLibs libs = Ctrl().Libs
	If libs == None || PlayerRef == None
		Return False
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousSuit) && PlayerRef.WornHasKeyword(libs.zad_DeviousSuit)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousCorset) && PlayerRef.WornHasKeyword(libs.zad_DeviousCorset)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousHarness) && PlayerRef.WornHasKeyword(libs.zad_DeviousHarness)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousBelt) && PlayerRef.WornHasKeyword(libs.zad_DeviousBelt)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousBra) && PlayerRef.WornHasKeyword(libs.zad_DeviousBra)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousHeavyBondage) && PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousBondageMittens) && PlayerRef.WornHasKeyword(libs.zad_DeviousBondageMittens)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousAnkleShackles) && PlayerRef.WornHasKeyword(libs.zad_DeviousAnkleShackles)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousCollar) && PlayerRef.WornHasKeyword(libs.zad_DeviousCollar)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousArmCuffs) && PlayerRef.WornHasKeyword(libs.zad_DeviousArmCuffs)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousLegCuffs) && PlayerRef.WornHasKeyword(libs.zad_DeviousLegCuffs)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousGloves) && PlayerRef.WornHasKeyword(libs.zad_DeviousGloves)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousBoots) && PlayerRef.WornHasKeyword(libs.zad_DeviousBoots)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousGag) && PlayerRef.WornHasKeyword(libs.zad_DeviousGag)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousBlindfold) && PlayerRef.WornHasKeyword(libs.zad_DeviousBlindfold)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousHood) && PlayerRef.WornHasKeyword(libs.zad_DeviousHood)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousPlugVaginal) && PlayerRef.WornHasKeyword(libs.zad_DeviousPlugVaginal)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousPlugAnal) && PlayerRef.WornHasKeyword(libs.zad_DeviousPlugAnal)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousPiercingsVaginal) && PlayerRef.WornHasKeyword(libs.zad_DeviousPiercingsVaginal)
		Return True
	EndIf
	If DeviceHasKW(akInv, akRend, libs.zad_DeviousPiercingsNipple) && PlayerRef.WornHasKeyword(libs.zad_DeviousPiercingsNipple)
		Return True
	EndIf
	; Fixes #08: Check actual rendered biped slot mask against currently worn DD render armors (e.g. Corset vs Harness on Slot 58)
	If akRend != None
		Int candMask = akRend.GetSlotMask()
		If candMask != 0
			Int bit = 0
			While bit < 32
				Int slotBit = Math.LeftShift(1, bit)
				If Math.LogicalAnd(candMask, slotBit) != 0
					Armor worn = PlayerRef.GetWornForm(slotBit) as Armor
					If worn != None && (worn.HasKeyword(libs.zad_Lockable) || worn.HasKeyword(libs.zad_InventoryDevice))
						Return True
					EndIf
				EndIf
				bit += 1
			EndWhile
		EndIf
	EndIf
	Return False
EndFunction

Bool Function IsCandidateCompliant(Armor akDev, Bool abAllowChastity, Bool abAllowHeavy, Bool abAllowSensory, Bool abRequireEscapable)
	zadLibs libs = Ctrl().Libs
	If akDev == None || libs == None
		Return False
	EndIf
	If DPTNative.IsScannerReady() && DPTNative.IsDeviceExcluded(akDev)
		Return False
	EndIf
	Armor rend = zadNativeFunctions.GetRenderDevice(akDev)
	If DeviceHasKW(akDev, rend, libs.zad_EffectEdgeOnly) || DeviceHasKW(akDev, rend, libs.zad_QuestItem) || DeviceHasKW(akDev, rend, libs.zad_BlockGeneric)
		Return False
	EndIf
	If !abAllowChastity && DeviceIsChastity(akDev, rend)
		Return False
	EndIf
	If !abAllowHeavy && DeviceIsHeavy(akDev, rend)
		Return False
	EndIf
	If !abAllowSensory && DeviceIsSensory(akDev, rend)
		Return False
	EndIf
	If DeviceOverlapsWorn(akDev, rend)
		Return False
	EndIf
	If abRequireEscapable && !IsDeviceEscapable(akDev)
		Return False
	EndIf
	Return True
EndFunction

; --- Fixes #07 & Preset Prefs: Match Dom bag items by primary zad_DeviousDevice KW & honor Active Preset! ---
Armor Function PullFromDomCache(Actor akDom, Keyword akSlotKw, Bool abRequireEscapable = False, Bool abAllowChastity = True, Bool abAllowHeavy = True, Bool abAllowSensory = True)
	EnsureArrays()
	If akDom == None || akSlotKw == None
		Return None
	EndIf
	DPTController c = Ctrl()
	Bool useNative = DPTNative.IsScannerReady()
	String effPreset = c.GetEffectivePresetId()
	Int prefMat = c.PreferredMaterial
	Int i = 0
	While i < _domDDCacheCount
		Armor a = _domDDCache[i]
		If a != None && akDom.GetItemCount(a) > 0
			Bool styleOk = False
			If useNative
				styleOk = (effPreset == "none") || DPTNative.DoesDeviceMatchPreset(a, effPreset)
			Else
				styleOk = (prefMat == 0) || NameMatchesMaterial(a.GetName(), prefMat)
			EndIf
			If styleOk
				Armor rend = zadNativeFunctions.GetRenderDevice(a)
				Keyword primaryKw = zadNativeFunctions.GetPropertyForm(a, "zad_DeviousDevice", None) as Keyword
				If primaryKw == akSlotKw || DeviceHasKW(a, rend, akSlotKw)
					If IsCandidateCompliant(a, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
						Return a
					EndIf
				EndIf
			EndIf
		EndIf
		i += 1
	EndWhile
	Return None
EndFunction

Bool Function NameMatchesMaterial(String asName, Int aiMat)
	If aiMat <= 0
		Return True
	EndIf
	If asName == ""
		Return False
	EndIf
	If aiMat == 1 ; Leather
		Return StringUtil.Find(asName, "leather") >= 0
	ElseIf aiMat == 2 ; Ebonite (includes Latex / Rubber lore variants)
		Return StringUtil.Find(asName, "ebonite") >= 0 || StringUtil.Find(asName, "latex") >= 0 || StringUtil.Find(asName, "rubber") >= 0
	ElseIf aiMat == 3 ; Metal
		Return StringUtil.Find(asName, "metal") >= 0 || StringUtil.Find(asName, "steel") >= 0 || StringUtil.Find(asName, "padded") >= 0 || StringUtil.Find(asName, "iron") >= 0 || StringUtil.Find(asName, "silver") >= 0 || StringUtil.Find(asName, "gold") >= 0 || StringUtil.Find(asName, "chain") >= 0
	ElseIf aiMat == 4 ; Iron
		Return StringUtil.Find(asName, "iron") >= 0 || StringUtil.Find(asName, "steel") >= 0 || StringUtil.Find(asName, "metal") >= 0
	ElseIf aiMat == 5 ; Rope
		Return StringUtil.Find(asName, "rope") >= 0 || StringUtil.Find(asName, "hemp") >= 0
	EndIf
	Return True
EndFunction

Bool Function NameMatchesExtra(String asName, String asExtra)
	If asExtra == ""
		Return True
	EndIf
	If asExtra == "full"
		Return StringUtil.Find(asName, "open") < 0
	EndIf
	Return StringUtil.Find(asName, asExtra) >= 0
EndFunction

Int Function CollectListArmors(LeveledItem akList, Armor[] akOut, Int aiCount, Int aiDepth)
	If akList == None || aiCount >= akOut.Length || aiDepth > 3
		Return aiCount
	EndIf
	Int num = akList.GetNumForms()
	If num <= 0
		Return aiCount
	EndIf
	Int startIdx = Utility.RandomInt(0, num - 1)
	Int step = 0
	While step < num && aiCount < akOut.Length
		Form f = akList.GetNthForm((startIdx + step) % num)
		Armor a = f as Armor
		If a != None
			akOut[aiCount] = a
			aiCount += 1
		Else
			LeveledItem subList = f as LeveledItem
			If subList != None
				aiCount = CollectListArmors(subList, akOut, aiCount, aiDepth + 1)
			EndIf
		EndIf
		step += 1
	EndWhile
	Return aiCount
EndFunction

Armor Function PickFromLeveledList(LeveledItem akList, Int aiMatFilter, String asColor, String asExtra, Bool abAllowUnfilteredFallback, Bool abAllowChastity, Bool abAllowHeavy, Bool abAllowSensory, Bool abRequireEscapable)
	If akList == None
		Return None
	EndIf
	Armor[] pool = new Armor[64]
	Int count = CollectListArmors(akList, pool, 0, 0)
	If count <= 0
		Return None
	EndIf
	Int start = Utility.RandomInt(0, count - 1)

	; Pass 1: Material + Color + Extra
	If aiMatFilter > 0 || asColor != "" || asExtra != ""
		Int i = 0
		While i < count
			Armor a1 = pool[(start + i) % count]
			If a1 != None
				String n1 = a1.GetName()
				Bool matOk1 = (aiMatFilter <= 0) || NameMatchesMaterial(n1, aiMatFilter)
				Bool colOk1 = (asColor == "") || (StringUtil.Find(n1, asColor) >= 0)
				Bool extOk1 = NameMatchesExtra(n1, asExtra)
				If matOk1 && colOk1 && extOk1 && IsCandidateCompliant(a1, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
					Return a1
				EndIf
			EndIf
			i += 1
		EndWhile
	EndIf

	; Pass 2: Material + Extra (relax Color while preserving Material!)
	If asColor != "" && (aiMatFilter > 0 || asExtra != "")
		Int i2 = 0
		While i2 < count
			Armor a2 = pool[(start + i2) % count]
			If a2 != None
				String n2 = a2.GetName()
				Bool matOk2 = (aiMatFilter <= 0) || NameMatchesMaterial(n2, aiMatFilter)
				Bool extOk2 = NameMatchesExtra(n2, asExtra)
				If matOk2 && extOk2 && IsCandidateCompliant(a2, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
					Return a2
				EndIf
			EndIf
			i2 += 1
		EndWhile
	EndIf

	; Pass 3: Material only (relax Extra & Color while STILL preserving Material!)
	If aiMatFilter > 0 && asExtra != ""
		Int i3 = 0
		While i3 < count
			Armor a3 = pool[(start + i3) % count]
			If a3 != None && NameMatchesMaterial(a3.GetName(), aiMatFilter) && IsCandidateCompliant(a3, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
				Return a3
			EndIf
			i3 += 1
		EndWhile
	EndIf

	; Pass 4: List-level fallback (used for dedicated material lists like zad_dev_collars_ebonite or when Material=None)
	If abAllowUnfilteredFallback
		If asColor != ""
			Int i4c = 0
			While i4c < count
				Armor a4c = pool[(start + i4c) % count]
				If a4c != None && StringUtil.Find(a4c.GetName(), asColor) >= 0 && IsCandidateCompliant(a4c, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
					Return a4c
				EndIf
				i4c += 1
			EndWhile
		EndIf
		Int i4 = 0
		While i4 < count
			Armor a4 = pool[(start + i4) % count]
			If a4 != None && IsCandidateCompliant(a4, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
				Return a4
			EndIf
			i4 += 1
		EndWhile
	EndIf
	Return None
EndFunction

Armor Function PickFromMultiLists(LeveledItem[] akLists, Int aiCount, Int aiMatFilter, String asColor, String asExtra, Bool abAllowUnfilteredFallback, Bool abAllowChastity, Bool abAllowHeavy, Bool abAllowSensory, Bool abRequireEscapable)
	If aiCount <= 0
		Return None
	EndIf
	Int start = Utility.RandomInt(0, aiCount - 1)
	Int i = 0
	While i < aiCount
		LeveledItem cur = akLists[(start + i) % aiCount]
		If cur != None
			Armor picked = PickFromLeveledList(cur, aiMatFilter, asColor, asExtra, abAllowUnfilteredFallback, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
			If picked != None
				Return picked
			EndIf
		EndIf
		i += 1
	EndWhile
	Return None
EndFunction

; --- Modern DD5/DDX LeveledList Picker (uses zadxQuest / zadDeviceLists so Ebonite, Metal, Rope, Leather & Colors truly work!) ---
Armor Function PickFromDDXLists(Keyword akSlotKw, String asExtraTags, Bool abRequireEscapable, Bool abAllowChastity, Bool abAllowHeavy, Bool abAllowSensory)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	zadDeviceLists dl = c.DLists
	If libs == None || dl == None || akSlotKw == None
		Return None
	EndIf

	Int mat = c.PreferredMaterial
	String col = c.GetColorTag()
	LeveledItem[] matLists = new LeveledItem[10]
	Int matCnt = 0
	LeveledItem genList = None

	If akSlotKw == libs.zad_DeviousCollar
		genList = dl.zad_dev_collars
		If mat == 1
			matLists[0] = dl.zad_dev_collars_leather
			matCnt = 1
		ElseIf mat == 2
			matLists[0] = dl.zad_dev_collars_ebonite
			matCnt = 1
		ElseIf mat == 3 || mat == 4
			matLists[0] = dl.zad_dev_collars_metal
			matCnt = 1
		ElseIf mat == 5
			matLists[0] = dl.zad_dev_collars_rope
			matCnt = 1
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousArmCuffs
		genList = dl.zad_dev_armcuffs
		If mat == 1
			matLists[0] = dl.zad_dev_armcuffs_leather
			matCnt = 1
		ElseIf mat == 2
			matLists[0] = dl.zad_dev_armcuffs_ebonite
			matCnt = 1
		ElseIf mat == 3 || mat == 4
			matLists[0] = dl.zad_dev_armcuffs_metal
			matCnt = 1
		ElseIf mat == 5
			matLists[0] = dl.zad_dev_armcuffs_rope
			matCnt = 1
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousLegCuffs
		genList = dl.zad_dev_legcuffs
		If mat == 1
			matLists[0] = dl.zad_dev_legcuffs_leather
			matCnt = 1
		ElseIf mat == 2
			matLists[0] = dl.zad_dev_legcuffs_ebonite
			matCnt = 1
		ElseIf mat == 3 || mat == 4
			matLists[0] = dl.zad_dev_legcuffs_metal
			matCnt = 1
		ElseIf mat == 5
			matLists[0] = dl.zad_dev_legcuffs_rope
			matCnt = 1
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousBoots
		genList = dl.zad_dev_boots
		If mat == 1
			matLists[0] = dl.zad_dev_boots_leather
			matCnt = 1
		ElseIf mat == 2
			matLists[0] = dl.zad_dev_boots_ebonite
			matCnt = 1
		ElseIf mat == 3 || mat == 4
			matLists[0] = dl.zad_dev_boots_metal
			matCnt = 1
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousGloves
		genList = dl.zad_dev_gloves
		If mat == 1
			matLists[0] = dl.zad_dev_gloves_leather
			matCnt = 1
		ElseIf mat == 2
			matLists[0] = dl.zad_dev_gloves_ebonite
			matCnt = 1
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousBondageMittens
		genList = dl.zad_dev_mittens
		If mat == 1
			matLists[0] = dl.zad_dev_mittens_leather
			matCnt = 1
		ElseIf mat == 2
			matLists[0] = dl.zad_dev_mittens_ebonite
			matCnt = 1
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousHarness
		genList = dl.zad_dev_harnesses
		If mat == 1
			matLists[0] = dl.zad_dev_harnesses_leather
			matCnt = 1
		ElseIf mat == 2
			matLists[0] = dl.zad_dev_harnesses_ebonite
			matCnt = 1
		ElseIf mat == 3 || mat == 4
			matLists[0] = dl.zad_dev_harnesses_metal
			matCnt = 1
		ElseIf mat == 5
			matLists[0] = dl.zad_dev_harnesses_rope
			matCnt = 1
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousCorset
		If abAllowChastity
			genList = dl.zad_dev_corsets
		Else
			genList = dl.zad_dev_corsets_regular
		EndIf
		If mat == 1
			matLists[0] = dl.zad_dev_corsets_leather
			matCnt = 1
		ElseIf mat == 2
			matLists[0] = dl.zad_dev_corsets_ebonite
			matCnt = 1
		ElseIf mat == 5
			matLists[0] = dl.zad_dev_corsets_rope
			matCnt = 1
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousBlindfold
		genList = dl.zad_dev_blindfolds
		If mat == 1
			matLists[0] = dl.zad_dev_blindfolds_leather
			matCnt = 1
		ElseIf mat == 2
			matLists[0] = dl.zad_dev_blindfolds_ebonite
			matCnt = 1
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousGag
		If asExtraTags == "ring"
			genList = dl.zad_dev_gags_ring
			If mat == 1
				matLists[0] = dl.zad_dev_gags_ring_leather
				matCnt = 1
			ElseIf mat == 2
				matLists[0] = dl.zad_dev_gags_ring_ebonite
				matCnt = 1
			ElseIf mat == 3 || mat == 4
				matLists[0] = dl.zad_dev_gags_metal
				matCnt = 1
			ElseIf mat == 5
				matLists[0] = dl.zad_dev_gags_rope
				matCnt = 1
			EndIf
		Else
			genList = dl.zad_dev_gags
			If mat == 1
				matLists[0] = dl.zad_dev_gags_ball_leather
				matLists[1] = dl.zad_dev_gags_panel_leather
				matLists[2] = dl.zad_dev_gags_ring_leather
				matLists[3] = dl.zad_dev_gags_muzzle_leather
				matCnt = 4
			ElseIf mat == 2
				matLists[0] = dl.zad_dev_gags_ball_ebonite
				matLists[1] = dl.zad_dev_gags_panel_ebonite
				matLists[2] = dl.zad_dev_gags_ring_ebonite
				matLists[3] = dl.zad_dev_gags_muzzle_ebonite
				matCnt = 4
			ElseIf mat == 3 || mat == 4
				matLists[0] = dl.zad_dev_gags_metal
				matCnt = 1
			ElseIf mat == 5
				matLists[0] = dl.zad_dev_gags_rope
				matCnt = 1
			EndIf
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousHeavyBondage
		genList = dl.zad_dev_heavyrestraints
		If mat == 1
			matLists[0] = dl.zad_dev_armbinders_leather
			matLists[1] = dl.zad_dev_elbowbinders_leather
			matCnt = 2
		ElseIf mat == 2
			matLists[0] = dl.zad_dev_armbinders_ebonite
			matLists[1] = dl.zad_dev_elbowbinders_ebonite
			matLists[2] = dl.zad_dev_boxbinders_ebonite
			matCnt = 3
		ElseIf mat == 3 || mat == 4
			matLists[0] = dl.zad_dev_yokes
			matLists[1] = dl.zad_dev_bb_yokes
			matLists[2] = dl.zad_dev_elbowshackles
			matLists[3] = dl.zad_dev_wristshackles
			matCnt = 4
		ElseIf mat == 5
			matLists[0] = dl.zad_dev_armbinders_rope
			matLists[1] = dl.zad_dev_elbowbinders_rope
			matCnt = 2
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousSuit
		genList = dl.zad_dev_suits
		If mat == 1
			matLists[0] = dl.zad_dev_suits_formaldresses_leather
			matLists[1] = dl.zad_dev_suits_hobbledresses_leather
			matLists[2] = dl.zad_dev_suits_relaxed_hobbledresses_leather
			matLists[3] = dl.zad_dev_suits_straitjackets_single_leather
			matLists[4] = dl.zad_dev_suits_straitjackets_dress_leather
			matLists[5] = dl.zad_dev_suits_straitjackets_legbinder_leather
			matCnt = 6
		ElseIf mat == 2
			matLists[0] = dl.zad_dev_suits_catsuits
			matLists[1] = dl.zad_dev_suits_straitjackets_catsuit
			matLists[2] = dl.zad_dev_suits_formaldresses_ebonite
			matLists[3] = dl.zad_dev_suits_hobbledresses_ebonite
			matLists[4] = dl.zad_dev_suits_relaxed_hobbledresses_ebonite
			matLists[5] = dl.zad_dev_suits_straitjackets_single_ebonite
			matLists[6] = dl.zad_dev_suits_straitjackets_dress_ebonite
			matLists[7] = dl.zad_dev_suits_straitjackets_legbinder_ebonite
			matLists[8] = dl.zad_dev_suits_boxbinderdresses
			matCnt = 9
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousBelt
		If asExtraTags == "full"
			genList = dl.zad_dev_chastitybelts_closed
		Else
			genList = dl.zad_dev_chastitybelts
		EndIf
	ElseIf akSlotKw == libs.zad_DeviousBra
		genList = dl.zad_dev_chastitybras
	ElseIf akSlotKw == libs.zad_DeviousHood
		genList = dl.zad_dev_hoods
	ElseIf akSlotKw == libs.zad_DeviousAnkleShackles
		genList = dl.zad_dev_ankleshackles
	ElseIf akSlotKw == libs.zad_DeviousPlugVaginal
		genList = dl.zad_dev_plugs_vaginal
	ElseIf akSlotKw == libs.zad_DeviousPlugAnal
		genList = dl.zad_dev_plugs_anal
	ElseIf akSlotKw == libs.zad_DeviousPiercingsVaginal
		genList = dl.zad_dev_piercings_vaginal
	ElseIf akSlotKw == libs.zad_DeviousPiercingsNipple
		genList = dl.zad_dev_piercings_nipple
	EndIf

	; 1. Dedicated material LeveledLists FIRST (all items are already the requested material!)
	If matCnt > 0
		Armor matHit = PickFromMultiLists(matLists, matCnt, 0, col, asExtraTags, True, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
		If matHit != None
			Return matHit
		EndIf
	EndIf

	; 2. General DDX LeveledList with strict Material-name filter (e.g. Black Ebonite Chastity Belt, Red Ebonite Hood)
	If genList != None && mat > 0
		Armor genMatHit = PickFromLeveledList(genList, mat, col, asExtraTags, False, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
		If genMatHit != None
			Return genMatHit
		EndIf
	EndIf

	; 3. General DDX LeveledList fallback (honoring Color & ExtraTags)
	If genList != None
		Armor genHit = PickFromLeveledList(genList, 0, col, asExtraTags, True, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
		If genHit != None
			Return genHit
		EndIf
	EndIf
	Return None
EndFunction

Armor Function TryPickCompliantByTags(Keyword akSlotKw, String asTags, String asSup, Bool abAllowChastity, Bool abAllowHeavy, Bool abAllowSensory, Bool abRequireEscapable)
	zadLibs libs = Ctrl().Libs
	If libs == None || akSlotKw == None || asTags == ""
		Return None
	EndIf
	Armor cand = libs.GetDeviceByTags(akSlotKw, asTags, True, asSup, False)
	If cand != None && IsCandidateCompliant(cand, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
		Return cand
	EndIf
	Return None
EndFunction

; --- Native C++ Full-Modlist Scanner FIRST (DeviousPlaytime.dll), graceful fallback to DDX LeveledLists & DDi tags! ---
Armor Function PickDeviceWithPrefs(Keyword akSlotKw, String asExtraTags = "", Bool abRequireEscapable = False, Bool abAllowChastity = True, Bool abAllowHeavy = True, Bool abAllowSensory = True)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || akSlotKw == None
		Return None
	EndIf

	; 0. Native C++ Full-Modlist DD Scanner (covers official DDX + all 3rd-party DD mods & custom JSON presets!)
	If DPTNative.IsScannerReady() && DPTNative.GetTotalScannedCount() > 0
		Return DPTNative.PickScannedDevice(PlayerRef, akSlotKw, c.GetEffectivePresetId(), asExtraTags, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
	EndIf

	; 1. Fallback when DLL is absent: Modern DD5 / DDX LeveledLists
	Armor ddxPicked = PickFromDDXLists(akSlotKw, asExtraTags, abRequireEscapable, abAllowChastity, abAllowHeavy, abAllowSensory)
	If ddxPicked != None
		Return ddxPicked
	EndIf

	String mat = c.GetMaterialTag()
	String altMat = c.GetMaterialAltTag()
	If altMat != "" && Utility.RandomInt(0, 1) == 0
		String swapMat = mat
		mat = altMat
		altMat = swapMat
	EndIf
	String col = c.GetColorTag()
	String sup = "edgeonly,quest"

	; 1. Try preference tiers in priority order (re-trying up to 2 times per tier for randomized tag pools)
	Int prefTry = 0
	While prefTry < 2
		Armor picked = None
		If mat != "" && col != ""
			String t1 = mat + "," + col
			If asExtraTags != ""
				t1 = t1 + "," + asExtraTags
			EndIf
			picked = TryPickCompliantByTags(akSlotKw, t1, sup, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
			If picked != None
				Return picked
			EndIf
		EndIf
		If altMat != "" && col != ""
			String t1b = altMat + "," + col
			If asExtraTags != ""
				t1b = t1b + "," + asExtraTags
			EndIf
			picked = TryPickCompliantByTags(akSlotKw, t1b, sup, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
			If picked != None
				Return picked
			EndIf
		EndIf
		If mat != ""
			String t2 = mat
			If asExtraTags != ""
				t2 = t2 + "," + asExtraTags
			EndIf
			picked = TryPickCompliantByTags(akSlotKw, t2, sup, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
			If picked != None
				Return picked
			EndIf
		EndIf
		If altMat != ""
			String t2b = altMat
			If asExtraTags != ""
				t2b = t2b + "," + asExtraTags
			EndIf
			picked = TryPickCompliantByTags(akSlotKw, t2b, sup, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
			If picked != None
				Return picked
			EndIf
		EndIf
		If col != ""
			String t3 = col
			If asExtraTags != ""
				t3 = t3 + "," + asExtraTags
			EndIf
			picked = TryPickCompliantByTags(akSlotKw, t3, sup, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
			If picked != None
				Return picked
			EndIf
		EndIf
		prefTry += 1
	EndWhile

	; 2. Try extra tags without material/color preference
	If asExtraTags != ""
		Int extraTry = 0
		While extraTry < 3
			Armor ep = TryPickCompliantByTags(akSlotKw, asExtraTags, sup, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
			If ep != None
				Return ep
			EndIf
			extraTry += 1
		EndWhile
	EndIf

	; 3. Generic fallback
	Int genTry = 0
	While genTry < 5
		Armor gp = libs.GetGenericDeviceByKeyword(akSlotKw)
		If gp != None && IsCandidateCompliant(gp, abAllowChastity, abAllowHeavy, abAllowSensory, abRequireEscapable)
			Return gp
		EndIf
		genTry += 1
	EndWhile
	Return None
EndFunction

Bool Function IsChannelBlockedByBelt(Bool abAnal)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || !PlayerRef.WornHasKeyword(libs.zad_DeviousBelt)
		Return False
	EndIf
	If abAnal
		Return !PlayerRef.WornHasKeyword(libs.zad_PermitAnal)
	EndIf
	Return !PlayerRef.WornHasKeyword(libs.zad_PermitVaginal)
EndFunction

Bool Function IsBreastBlockedByBra()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || !PlayerRef.WornHasKeyword(libs.zad_DeviousBra)
		Return False
	EndIf
	Return !PlayerRef.WornHasKeyword(libs.zad_BraNoBlockPiercings)
EndFunction

Bool Function HasVibratingDevice()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || PlayerRef == None
		Return False
	EndIf
	If PlayerRef.WornHasKeyword(libs.zad_DeviousPlugVaginal)
		Armor a0 = GetWornDeviceAny(libs.zad_DeviousPlugVaginal)
		If a0 != None && IsArmorVibratingToy(a0)
			Return True
		EndIf
	EndIf
	If PlayerRef.WornHasKeyword(libs.zad_DeviousPlugAnal)
		Armor a1 = GetWornDeviceAny(libs.zad_DeviousPlugAnal)
		If a1 != None && IsArmorVibratingToy(a1)
			Return True
		EndIf
	EndIf
	If PlayerRef.WornHasKeyword(libs.zad_DeviousPiercingsVaginal)
		Armor a2 = GetWornDeviceAny(libs.zad_DeviousPiercingsVaginal)
		If a2 != None && IsArmorVibratingToy(a2)
			Return True
		EndIf
	EndIf
	If PlayerRef.WornHasKeyword(libs.zad_DeviousPiercingsNipple)
		Armor a3 = GetWornDeviceAny(libs.zad_DeviousPiercingsNipple)
		If a3 != None && IsArmorVibratingToy(a3)
			Return True
		EndIf
	EndIf
	Return False
EndFunction

Bool Function EquipKeywordDevice(Keyword akSlotKw, String asExtraTags = "", Bool abRequireEscapable = False, Bool abAllowChastity = True, Bool abAllowHeavy = True, Bool abAllowSensory = True, Int aiExpectedEpoch = -1)
	Return EquipKeywordDeviceInternal(akSlotKw, asExtraTags, abRequireEscapable, abAllowChastity, abAllowHeavy, abAllowSensory, aiExpectedEpoch, -1)
EndFunction

Bool Function EquipKeywordDeviceInternal(Keyword akSlotKw, String asExtraTags, Bool abRequireEscapable, Bool abAllowChastity, Bool abAllowHeavy, Bool abAllowSensory, Int aiExpectedEpoch, Int aiExpectedTamperToken)
	Return EquipKeywordOrFallback(akSlotKw, asExtraTags, abRequireEscapable, abAllowChastity, abAllowHeavy, abAllowSensory, aiExpectedEpoch, aiExpectedTamperToken, None)
EndFunction

Bool Function EquipKeywordOrFallback(Keyword akSlotKw, String asExtraTags, Bool abRequireEscapable, Bool abAllowChastity, Bool abAllowHeavy, Bool abAllowSensory, Int aiExpectedEpoch, Int aiExpectedTamperToken, Armor akFallback)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	Int myEpoch = aiExpectedEpoch
	If myEpoch < 0
		myEpoch = c.SessionEpoch
	EndIf
	If libs == None || akSlotKw == None || c.SessionEpoch != myEpoch || !CanContinueTamperEquip(myEpoch, aiExpectedTamperToken) || PlayerRef.WornHasKeyword(akSlotKw)
		Return False
	EndIf
	; Always enforce global hard limits & Bound & Exposed zero-chastity guarantee!
	Bool effChastity = abAllowChastity && (c.Strategy != 1)
	Bool effHeavy = abAllowHeavy && c.AllowHeavyBondage && (c.SessionMode != 1 || c.TravelAllowHeavy)
	If akSlotKw == libs.zad_DeviousPlugVaginal && IsChannelBlockedByBelt(False)
		Return False
	EndIf
	If akSlotKw == libs.zad_DeviousPlugAnal && IsChannelBlockedByBelt(True)
		Return False
	EndIf
	If akSlotKw == libs.zad_DeviousPiercingsVaginal && IsChannelBlockedByBelt(False)
		Return False
	EndIf
	If akSlotKw == libs.zad_DeviousPiercingsNipple && IsBreastBlockedByBra()
		Return False
	EndIf

	Int source = 2 ; ModSpawned by default
	Actor ownerDom = None
	Armor dev = akFallback
	If dev == None
		dev = PullFromDomCache(c.ContractDomRef, akSlotKw, abRequireEscapable, effChastity, effHeavy, abAllowSensory)
		If dev != None
			source = 1 ; FromDom
			ownerDom = c.ContractDomRef
		Else
			dev = PickDeviceWithPrefs(akSlotKw, asExtraTags, abRequireEscapable, effChastity, effHeavy, abAllowSensory)
		EndIf
	ElseIf !IsCandidateCompliant(dev, effChastity, effHeavy, abAllowSensory, abRequireEscapable)
		Return False
	EndIf
	If dev == None || c.SessionEpoch != myEpoch || !CanContinueTamperEquip(myEpoch, aiExpectedTamperToken)
		Return False
	EndIf
	; Check the worn form, including suits selected through a secondary slot.
	; The native picker and the Dom inventory both converge here before transfer.
	If c.Strategy == 0 && (akSlotKw == libs.zad_DeviousSuit || akSlotKw == libs.zad_DeviousHarness || akSlotKw == libs.zad_DeviousCorset)
		Armor wornForm = zadNativeFunctions.GetRenderDevice(dev)
		If DeviceHasKW(dev, wornForm, libs.zad_DeviousSuit) && (!wornForm || !wornForm.HasKeyword(libs.zad_PermitVaginal))
			Return False
		EndIf
	EndIf
	If source == 2 && PlayerRef.GetItemCount(dev) > 0
		source = 0 ; PlayerOwned
	EndIf

	; Fixes #02 & #11: Pre-reserve a ledger slot BEFORE inventory transfer / DD LockDevice!
	; If ledger is full (24/24), abort cleanly without locking an untrackable device!
	Int slot = ReserveAppliedSlot(dev, source, ownerDom)
	If slot < 0
		Return False
	EndIf

	Int playerCountBefore = PlayerRef.GetItemCount(dev)
	If source == 1 && ownerDom != None
		Int domBefore = ownerDom.GetItemCount(dev)
		ownerDom.RemoveItem(dev, 1, True, PlayerRef)
		If PlayerRef.GetItemCount(dev) <= playerCountBefore && ownerDom.GetItemCount(dev) >= domBefore
			ClearSlot(slot)
			Return False
		EndIf
	EndIf

	Bool recheckTamper = aiExpectedTamperToken >= 0
	If recheckTamper
		effChastity = abAllowChastity && (c.Strategy != 1)
		effHeavy = abAllowHeavy && c.AllowHeavyBondage && (c.SessionMode != 1 || c.TravelAllowHeavy)
		recheckTamper = !CanContinueTamperEquip(myEpoch, aiExpectedTamperToken) || !IsCandidateCompliant(dev, effChastity, effHeavy, abAllowSensory, abRequireEscapable)
	EndIf
	If c.SessionEpoch != myEpoch || recheckTamper
		If source == 1 && ownerDom != None && PlayerRef.GetItemCount(dev) > playerCountBefore
			_appliedState[slot] = 2
			TryReturnPendingSlot(slot)
		Else
			ClearSlot(slot)
		EndIf
		Return False
	EndIf

	Bool locked = libs.LockDevice(PlayerRef, dev, False)
	If CanContinueTamperEquip(myEpoch, aiExpectedTamperToken)
		Utility.Wait(0.15)
	EndIf

	; Fixes #02: If OOC/Safeword invalidated epoch while DD equip was in flight, immediately undo & return!
	If c.SessionEpoch != myEpoch
		Armor rendAbort = zadNativeFunctions.GetRenderDevice(dev)
		If IsDeviceActuallyWorn(dev, akSlotKw)
			SafeUnlockDevice(dev, rendAbort, akSlotKw, (source == 2), False)
			Utility.Wait(0.15)
		EndIf
		If IsDeviceActuallyWorn(dev, akSlotKw)
			; Still locked despite rollback -> leave recorded as Locked so next OOC/Retry catches it!
			_appliedState[slot] = 1
		ElseIf source == 1 && ownerDom != None && PlayerRef.GetItemCount(dev) > playerCountBefore
			_appliedState[slot] = 2
			TryReturnPendingSlot(slot)
		ElseIf source == 2 && PlayerRef.GetItemCount(dev) > playerCountBefore
			PlayerRef.RemoveItem(dev, 1, True)
			ClearSlot(slot)
		Else
			ClearSlot(slot)
		EndIf
		Return False
	EndIf

	; A reload stops the batch but keeps any device the lock call actually equipped.
	Bool current = CanContinueTamperEquip(myEpoch, aiExpectedTamperToken)
	If (locked || !current) && IsDeviceActuallyWorn(dev, akSlotKw)
		_appliedState[slot] = 1
		Return current
	EndIf

	; Rollback on equip failure
	If source == 1 && ownerDom != None && PlayerRef.GetItemCount(dev) > playerCountBefore
		_appliedState[slot] = 2
		TryReturnPendingSlot(slot)
	ElseIf source == 2 && PlayerRef.GetItemCount(dev) > playerCountBefore
		PlayerRef.RemoveItem(dev, 1, True)
		ClearSlot(slot)
	Else
		ClearSlot(slot)
	EndIf
	Return False
EndFunction

String Function AppendTag(String asList, String asTag)
	If asTag == ""
		Return asList
	EndIf
	If asList == ""
		Return asTag
	EndIf
	Return asList + ", " + asTag
EndFunction

; --- Cohesive 5-Stage Opening Outfit Blueprint (Multi-Keyword Aware, Strict Layering!) ---
; Stage 1: Inner Toys (Plugs & Piercings BEFORE any Chastity/Suit/Heavy)
; Stage 2: Silhouette & Foundation (Suit / Corset / Harness / Collar / Cuffs / Heels / Gloves)
; Stage 3: Chastity Layer (Chastity & Discipline ONLY; Bound & Exposed strictly 0%)
; Stage 4: Sensory Deprivation (Bound & Exposed / Chastity high opening chance; Tease & Flirt saved for Phase 2!)
; Stage 5: Heavy Mobility Restraints (Mittens / Heavy Bondage / Ankle Shackles LAST, honoring AllowHeavyBondage)
Int Function EquipOpeningOutfitBlueprint(Int aiExpectedEpoch)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	_lastOutfitSummary = ""
	If libs == None || PlayerRef == None || c.SessionEpoch != aiExpectedEpoch
		Return 0
	EndIf

	Int strat = c.Strategy
	Bool allowHeavy = c.AllowHeavyBondage
	Bool allowChast = (strat == 2)
	Bool allowSensOpening = (strat != 0)

	Int equipped = 0
	Bool addedToys = False
	Bool addedSuit = False
	Bool addedFoundation = False
	Bool addedChastity = False
	Bool addedSensory = False
	Bool addedHeavy = False

	; === STAGE 1: Inner Toys (ALWAYS first so belts/corsets/suits never block insertion!) ===
	If c.SessionEpoch != aiExpectedEpoch
		Return equipped
	EndIf
	If strat == 0
		If EquipTeaseToy(aiExpectedEpoch)
			equipped += 1
			addedToys = True
		EndIf
	ElseIf !PlayerRef.WornHasKeyword(libs.zad_DeviousPlugVaginal)
		If EquipKeywordDevice(libs.zad_DeviousPlugVaginal, "soulgem", False, False, False, False, aiExpectedEpoch)
			equipped += 1
			addedToys = True
		EndIf
	EndIf
	If c.SessionEpoch != aiExpectedEpoch
		Return equipped
	EndIf
	Int analChance = 20
	Int nipChance = 55
	Int vagPChance = 40
	If strat == 1
		analChance = 50
		nipChance = 75
		vagPChance = 65
	ElseIf strat == 2
		analChance = 70
		nipChance = 60
		vagPChance = 55
	EndIf
	If !PlayerRef.WornHasKeyword(libs.zad_DeviousPlugAnal) && Utility.RandomInt(1, 100) <= analChance
		If EquipKeywordDevice(libs.zad_DeviousPlugAnal, "soulgem", False, False, False, False, aiExpectedEpoch)
			equipped += 1
			addedToys = True
		EndIf
	EndIf
	If c.SessionEpoch != aiExpectedEpoch
		Return equipped
	EndIf
	If !PlayerRef.WornHasKeyword(libs.zad_DeviousPiercingsNipple) && Utility.RandomInt(1, 100) <= nipChance
		If EquipKeywordDevice(libs.zad_DeviousPiercingsNipple, "", False, False, False, False, aiExpectedEpoch)
			equipped += 1
			addedToys = True
		EndIf
	EndIf
	If c.SessionEpoch != aiExpectedEpoch
		Return equipped
	EndIf
	If !PlayerRef.WornHasKeyword(libs.zad_DeviousPiercingsVaginal) && Utility.RandomInt(1, 100) <= vagPChance
		If EquipKeywordDevice(libs.zad_DeviousPiercingsVaginal, "", False, False, False, False, aiExpectedEpoch)
			equipped += 1
			addedToys = True
		EndIf
	EndIf

	; === STAGE 2: Core Silhouette & Foundation (Multi-Keyword Aware!) ===
	If c.SessionEpoch != aiExpectedEpoch
		Return equipped
	EndIf
	; Allow heavy-bearing suits (e.g. Catsuit Binder) ONLY in Exposed/Chastity when AllowHeavyBondage is ON!
	Bool stage2HeavyOk = allowHeavy && (strat != 0)
	Int suitChance = 35
	If strat != 0
		suitChance = 45
	EndIf
	If !PlayerRef.WornHasKeyword(libs.zad_DeviousSuit) && Utility.RandomInt(1, 100) <= suitChance
		If EquipKeywordDevice(libs.zad_DeviousSuit, "", False, allowChast, stage2HeavyOk, allowSensOpening, aiExpectedEpoch)
			equipped += 1
			addedSuit = True
			If PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage)
				addedHeavy = True
			EndIf
			If PlayerRef.WornHasKeyword(libs.zad_DeviousBelt) || PlayerRef.WornHasKeyword(libs.zad_DeviousBra)
				addedChastity = True
			EndIf
		EndIf
	EndIf

	If c.SessionEpoch != aiExpectedEpoch
		Return equipped
	EndIf
	Int corsetChance = 55
	Int harnessChance = 45
	If strat == 1
		corsetChance = 50
		harnessChance = 60
	ElseIf strat == 2
		corsetChance = 65
		harnessChance = 45
	EndIf
	If !PlayerRef.WornHasKeyword(libs.zad_DeviousCorset) && Utility.RandomInt(1, 100) <= corsetChance
		If EquipKeywordDevice(libs.zad_DeviousCorset, "", False, allowChast, False, False, aiExpectedEpoch)
			equipped += 1
			addedFoundation = True
			If PlayerRef.WornHasKeyword(libs.zad_DeviousBelt) || PlayerRef.WornHasKeyword(libs.zad_DeviousBra)
				addedChastity = True
			EndIf
		EndIf
	EndIf
	If c.SessionEpoch != aiExpectedEpoch
		Return equipped
	EndIf
	If !PlayerRef.WornHasKeyword(libs.zad_DeviousHarness) && Utility.RandomInt(1, 100) <= harnessChance
		If EquipKeywordDevice(libs.zad_DeviousHarness, "", False, allowChast, False, False, aiExpectedEpoch)
			equipped += 1
			addedFoundation = True
		EndIf
	EndIf

	If c.SessionEpoch != aiExpectedEpoch
		Return equipped
	EndIf
	Int collarChance = 85
	Int cuffChance = 65
	Int legCuffChance = 50
	Int bootsChance = 55
	If strat == 1
		collarChance = 100
		cuffChance = 85
		legCuffChance = 85
		bootsChance = 75
	ElseIf strat == 2
		collarChance = 100
		cuffChance = 80
		legCuffChance = 75
		bootsChance = 65
	EndIf
	If !PlayerRef.WornHasKeyword(libs.zad_DeviousCollar) && Utility.RandomInt(1, 100) <= collarChance
		If EquipKeywordDevice(libs.zad_DeviousCollar, "", False, False, False, False, aiExpectedEpoch)
			equipped += 1
			addedFoundation = True
		EndIf
	EndIf
	If c.SessionEpoch != aiExpectedEpoch
		Return equipped
	EndIf
	If !PlayerRef.WornHasKeyword(libs.zad_DeviousArmCuffs) && Utility.RandomInt(1, 100) <= cuffChance
		If EquipKeywordDevice(libs.zad_DeviousArmCuffs, "", False, False, False, False, aiExpectedEpoch)
			equipped += 1
			addedFoundation = True
		EndIf
	EndIf
	If c.SessionEpoch != aiExpectedEpoch
		Return equipped
	EndIf
	If !PlayerRef.WornHasKeyword(libs.zad_DeviousLegCuffs) && Utility.RandomInt(1, 100) <= legCuffChance
		If EquipKeywordDevice(libs.zad_DeviousLegCuffs, "", False, False, False, False, aiExpectedEpoch)
			equipped += 1
			addedFoundation = True
		EndIf
	EndIf
	If c.SessionEpoch != aiExpectedEpoch
		Return equipped
	EndIf
	If !PlayerRef.WornHasKeyword(libs.zad_DeviousBoots) && Utility.RandomInt(1, 100) <= bootsChance
		If EquipKeywordDevice(libs.zad_DeviousBoots, "", False, False, False, False, aiExpectedEpoch)
			equipped += 1
			addedFoundation = True
		EndIf
	EndIf
	If c.SessionEpoch != aiExpectedEpoch
		Return equipped
	EndIf
	If (strat == 0 || !allowHeavy) && !PlayerRef.WornHasKeyword(libs.zad_DeviousGloves) && Utility.RandomInt(1, 100) <= 40
		If EquipKeywordDevice(libs.zad_DeviousGloves, "", False, False, False, False, aiExpectedEpoch)
			equipped += 1
			addedFoundation = True
		EndIf
	EndIf

	; === STAGE 3: Chastity Layer (Chastity & Discipline ONLY; skips if Chastity Corset/Suit already satisfied it!) ===
	If strat == 2 && c.SessionEpoch == aiExpectedEpoch
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousBelt)
			If EquipKeywordDevice(libs.zad_DeviousBelt, "full", False, True, False, False, aiExpectedEpoch)
				equipped += 1
				addedChastity = True
			EndIf
		EndIf
		If c.SessionEpoch != aiExpectedEpoch
			Return equipped
		EndIf
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousBra) && Utility.RandomInt(1, 100) <= 65
			If EquipKeywordDevice(libs.zad_DeviousBra, "", False, True, False, False, aiExpectedEpoch)
				equipped += 1
				addedChastity = True
			EndIf
		EndIf
	EndIf

	; === STAGE 4: Sensory Deprivation (High opening chance for Exposed/Chastity; saved for Phase 2 in Tease & Flirt!) ===
	If allowSensOpening && c.SessionEpoch == aiExpectedEpoch
		Int gagChance = c.GetConfig().GetIniInt("Director", "iOpeningGagChanceExposed", 80)
		Int bfChance = c.GetConfig().GetIniInt("Director", "iOpeningBlindfoldChanceExposed", 50)
		If strat == 2
			gagChance = c.GetConfig().GetIniInt("Director", "iOpeningGagChanceChastity", 85)
			bfChance = c.GetConfig().GetIniInt("Director", "iOpeningBlindfoldChanceChastity", 60)
		EndIf
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousGag) && Utility.RandomInt(1, 100) <= gagChance
			String gagTag = ""
			If strat == 1 && Utility.RandomInt(0, 1) == 0
				gagTag = "ring"
			EndIf
			If EquipKeywordDevice(libs.zad_DeviousGag, gagTag, False, False, False, True, aiExpectedEpoch)
				equipped += 1
				addedSensory = True
			EndIf
		EndIf
		If c.SessionEpoch != aiExpectedEpoch
			Return equipped
		EndIf
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousBlindfold) && Utility.RandomInt(1, 100) <= bfChance
			If EquipKeywordDevice(libs.zad_DeviousBlindfold, "", False, False, False, True, aiExpectedEpoch)
				equipped += 1
				addedSensory = True
			EndIf
		EndIf
	EndIf

	; === STAGE 5: Heavy Mobility Restraints (ALWAYS LAST! Skips HeavyBondage if Catsuit Binder already filled it!) ===
	If allowHeavy && strat != 0 && c.SessionEpoch == aiExpectedEpoch
		Int heavyChance = c.GetConfig().GetIniInt("Director", "iOpeningHeavyChanceExposed", 100)
		Int mittenChance = c.GetConfig().GetIniInt("Director", "iOpeningMittenChanceExposed", 70)
		Int shackleChance = c.GetConfig().GetIniInt("Director", "iOpeningShackleChanceExposed", 65)
		If strat == 2
			heavyChance = c.GetConfig().GetIniInt("Director", "iOpeningHeavyChanceChastity", 75)
			mittenChance = c.GetConfig().GetIniInt("Director", "iOpeningMittenChanceChastity", 55)
			shackleChance = c.GetConfig().GetIniInt("Director", "iOpeningShackleChanceChastity", 55)
		EndIf
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousBondageMittens) && !PlayerRef.WornHasKeyword(libs.zad_DeviousGloves) && Utility.RandomInt(1, 100) <= mittenChance
			If EquipKeywordDevice(libs.zad_DeviousBondageMittens, "", False, False, True, False, aiExpectedEpoch)
				equipped += 1
				addedHeavy = True
			EndIf
		EndIf
		If c.SessionEpoch != aiExpectedEpoch
			Return equipped
		EndIf
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousAnkleShackles) && Utility.RandomInt(1, 100) <= shackleChance
			If EquipKeywordDevice(libs.zad_DeviousAnkleShackles, "", False, False, True, False, aiExpectedEpoch)
				equipped += 1
				addedHeavy = True
			EndIf
		EndIf
		If c.SessionEpoch != aiExpectedEpoch
			Return equipped
		EndIf
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage) && Utility.RandomInt(1, 100) <= heavyChance
			If EquipKeywordDevice(libs.zad_DeviousHeavyBondage, "", False, allowChast, True, allowSensOpening, aiExpectedEpoch)
				equipped += 1
				addedHeavy = True
			EndIf
		EndIf
	EndIf

	String summary = ""
	If addedToys
		summary = AppendTag(summary, "toys")
	EndIf
	If addedSuit
		summary = AppendTag(summary, "bodysuit")
	EndIf
	If addedFoundation
		summary = AppendTag(summary, "cuffs/harness")
	EndIf
	If addedChastity
		summary = AppendTag(summary, "chastity")
	EndIf
	If addedSensory
		summary = AppendTag(summary, "sensory")
	EndIf
	If addedHeavy
		summary = AppendTag(summary, "heavy bondage")
	EndIf
	_lastOutfitSummary = summary
	Return equipped
EndFunction

; --- Best Hidden Vibrating Slot Helper (prefers Grand Soulgem -> Soulgem -> fallback; honors device_exclusions.json!) ---
Bool Function EquipBestVibratingSlot(Keyword akSlotKw, Int aiExpectedEpoch)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || akSlotKw == None || PlayerRef == None || c.SessionEpoch != aiExpectedEpoch
		Return False
	EndIf
	If PlayerRef.WornHasKeyword(akSlotKw)
		Return False
	EndIf
	Bool isPlug = (akSlotKw == libs.zad_DeviousPlugVaginal || akSlotKw == libs.zad_DeviousPlugAnal)
	If isPlug
		; 1. Prefer DDX Grand Soulgem Plug (highest DD self-vibrate strength) if not excluded
		If EquipKeywordDevice(akSlotKw, "grand", False, False, False, False, aiExpectedEpoch)
			Armor eqG = GetWornDeviceAny(akSlotKw)
			If eqG != None && IsArmorVibratingToy(eqG)
				Return True
			EndIf
			If eqG != None
				UnlockSpecificAppliedDevice(eqG)
			EndIf
		EndIf
		If c.SessionEpoch != aiExpectedEpoch
			Return False
		EndIf
	EndIf
	; 2. Standard soulgem vibrating plug / piercing
	If EquipKeywordDevice(akSlotKw, "soulgem", False, False, False, False, aiExpectedEpoch)
		Armor eqS = GetWornDeviceAny(akSlotKw)
		If eqS != None && IsArmorVibratingToy(eqS)
			Return True
		EndIf
		If eqS != None
			UnlockSpecificAppliedDevice(eqS)
		EndIf
	EndIf
	If c.SessionEpoch != aiExpectedEpoch
		Return False
	EndIf
	; 3. Direct non-excluded DD fallback for guaranteed vibrating capability
	Armor fb = None
	If akSlotKw == libs.zad_DeviousPlugVaginal
		fb = libs.plugSoulgemVag
	ElseIf akSlotKw == libs.zad_DeviousPlugAnal
		fb = libs.plugSoulgemAn
	ElseIf akSlotKw == libs.zad_DeviousPiercingsVaginal
		fb = libs.piercingVSoul
	ElseIf akSlotKw == libs.zad_DeviousPiercingsNipple
		fb = libs.piercingNSoul
	EndIf
	; The fixed fallback needs the same slot reservation and cancellation rollback.
	If fb != None && c.SessionEpoch == aiExpectedEpoch
		Return EquipKeywordOrFallback(akSlotKw, "", False, False, False, False, aiExpectedEpoch, -1, fb)
	EndIf
	Return False
EndFunction

; Tease & Flirt only. Rotate the first choice so no single slot is compulsory.
; Extras can add variety, but never fill the vaginal slot just to add a toy.
Bool Function EquipTeaseToy(Int aiExpectedEpoch, Bool abExtra = False)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If !libs || !PlayerRef || c.Strategy != 0 || c.SessionEpoch != aiExpectedEpoch
		Return False
	EndIf
	Bool needVibration = !HasVibratingDevice()
	If !needVibration && !abExtra
		Return False
	EndIf
	Keyword[] slots = new Keyword[3]
	slots[0] = libs.zad_DeviousPlugAnal
	slots[1] = libs.zad_DeviousPiercingsNipple
	slots[2] = libs.zad_DeviousPiercingsVaginal
	Int first = Utility.RandomInt(0, 2)
	Int i = 0
	While i < 3 && c.SessionEpoch == aiExpectedEpoch && c.Strategy == 0
		Keyword kw = slots[(first + i) % 3]
		If kw && !PlayerRef.WornHasKeyword(kw)
			If needVibration
				If EquipBestVibratingSlot(kw, aiExpectedEpoch)
					Return True
				EndIf
			Else
				String tag = ""
				If kw == libs.zad_DeviousPlugAnal
					tag = "soulgem"
				EndIf
				If EquipKeywordDevice(kw, tag, False, False, False, False, aiExpectedEpoch)
					Return True
				EndIf
			EndIf
		EndIf
		i += 1
	EndWhile
	If needVibration && c.SessionEpoch == aiExpectedEpoch && c.Strategy == 0 && !HasVibratingDevice()
		Return EquipBestVibratingSlot(libs.zad_DeviousPlugVaginal, aiExpectedEpoch)
	EndIf
	Return False
EndFunction

; --- Strategy-Aware Hidden Vibrating Toy Prep (for Travel Loop opening & Public Show / Adventure Endurance!) ---
; Tease & Flirt: prefer a non-blocking toy and keep the optional anal roll
; Bound & Exposed: 3-4 hidden vibrating toys (Vaginal Plug -> Vaginal Piercing -> Anal Plug -> Nipple Piercings)
; Chastity & Discipline: 2-3 hidden vibrating toys BEFORE belt lock (Vaginal Plug -> Anal Plug -> Piercing)
Int Function EnsureOutdoorVibratingToys(Int aiExpectedEpoch)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || PlayerRef == None || c.SessionEpoch != aiExpectedEpoch
		Return 0
	EndIf
	Int added = 0
	Int strat = c.Strategy

	If strat == 0
		If EquipTeaseToy(aiExpectedEpoch)
			added += 1
		EndIf
		If c.SessionEpoch == aiExpectedEpoch && !PlayerRef.WornHasKeyword(libs.zad_DeviousPlugAnal) && !IsChannelBlockedByBelt(True) && Utility.RandomInt(1, 100) <= 50
			If Utility.RandomInt(0, 1) == 0
				If EquipBestVibratingSlot(libs.zad_DeviousPlugAnal, aiExpectedEpoch)
					added += 1
				EndIf
			ElseIf EquipKeywordDevice(libs.zad_DeviousPlugAnal, "", False, False, False, False, aiExpectedEpoch)
				added += 1
			EndIf
		EndIf
		Return added
	EndIf

	; Bound & Exposed (target 3-4 hidden vibrating slots) or Chastity & Discipline (target 2-3 hidden vibrating slots)
	Int targetVib = 3
	If strat == 1
		targetVib = Utility.RandomInt(3, 4)
	Else
		targetVib = Utility.RandomInt(2, 3)
	EndIf

	Keyword[] order = new Keyword[4]
	If strat == 1
		order[0] = libs.zad_DeviousPlugVaginal
		order[1] = libs.zad_DeviousPiercingsVaginal
		order[2] = libs.zad_DeviousPlugAnal
		order[3] = libs.zad_DeviousPiercingsNipple
	Else
		order[0] = libs.zad_DeviousPlugVaginal
		order[1] = libs.zad_DeviousPlugAnal
		order[2] = libs.zad_DeviousPiercingsVaginal
		order[3] = libs.zad_DeviousPiercingsNipple
	EndIf

	Int curVib = 0
	Int k = 0
	While k < 4
		If PlayerRef.WornHasKeyword(order[k])
			Armor w = GetWornDeviceAny(order[k])
			If w != None && IsArmorVibratingToy(w)
				curVib += 1
			EndIf
		EndIf
		k += 1
	EndWhile

	Int i = 0
	While i < 4 && curVib < targetVib && c.SessionEpoch == aiExpectedEpoch
		Keyword slotKw = order[i]
		If !PlayerRef.WornHasKeyword(slotKw)
			Bool blocked = False
			If (slotKw == libs.zad_DeviousPlugVaginal || slotKw == libs.zad_DeviousPiercingsVaginal) && IsChannelBlockedByBelt(False)
				blocked = True
			ElseIf slotKw == libs.zad_DeviousPlugAnal && IsChannelBlockedByBelt(True)
				blocked = True
			ElseIf slotKw == libs.zad_DeviousPiercingsNipple && IsBreastBlockedByBra()
				blocked = True
			EndIf
			If !blocked && EquipBestVibratingSlot(slotKw, aiExpectedEpoch)
				added += 1
				curVib += 1
			EndIf
		EndIf
		i += 1
	EndWhile
	Return added
EndFunction

; --- Travel Loop Opening Prep (strategy-aware hidden vibrating toys + collar/chastity) ---
Int Function EquipTravelOpeningGear(Int aiExpectedEpoch)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || PlayerRef == None || c.SessionEpoch != aiExpectedEpoch
		Return 0
	EndIf
	Int count = EnsureOutdoorVibratingToys(aiExpectedEpoch)
	If c.SessionEpoch == aiExpectedEpoch && !PlayerRef.WornHasKeyword(libs.zad_DeviousCollar) && Utility.RandomInt(1, 100) <= 65
		If EquipKeywordDevice(libs.zad_DeviousCollar, "", False, False, False, False, aiExpectedEpoch)
			count += 1
		EndIf
	EndIf
	If c.SessionEpoch == aiExpectedEpoch && c.Strategy == 2 && !PlayerRef.WornHasKeyword(libs.zad_DeviousBelt)
		If EquipKeywordDevice(libs.zad_DeviousBelt, "full", False, True, False, False, aiExpectedEpoch)
			count += 1
		EndIf
	EndIf
	Return count
EndFunction

; --- Anti-Tampering: Re-Equip a Device the Player Unauthorizedly Removed ---
Bool Function ReEquipRemovedDevice(Armor akInvDev, Keyword akSlotKw, Int aiExpectedEpoch, Int aiExpectedTamperToken)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || akInvDev == None || PlayerRef == None || !CanContinueTamperEquip(aiExpectedEpoch, aiExpectedTamperToken)
		Return False
	EndIf
	If IsDeviceActuallyWorn(akInvDev, akSlotKw)
		Return True
	EndIf
	If DPTNative.IsScannerReady() && DPTNative.IsDeviceExcluded(akInvDev)
		Return False
	EndIf
	Armor rend = zadNativeFunctions.GetRenderDevice(akInvDev)
	If DeviceHasKW(akInvDev, rend, libs.zad_QuestItem) || DeviceHasKW(akInvDev, rend, libs.zad_EffectEdgeOnly) || DeviceHasKW(akInvDev, rend, libs.zad_BlockGeneric)
		Return False
	EndIf
	If DeviceOverlapsWorn(akInvDev, rend)
		Return False
	EndIf
	Keyword kw = akSlotKw
	If kw == None
		kw = zadNativeFunctions.GetPropertyForm(akInvDev, "zad_DeviousDevice", None) as Keyword
	EndIf
	If DeviceIsHeavy(akInvDev, rend) && (!c.AllowHeavyBondage || (c.SessionMode == 1 && !c.TravelAllowHeavy))
		Return False
	EndIf
	If kw == libs.zad_DeviousPlugVaginal || kw == libs.zad_DeviousPiercingsVaginal
		If IsChannelBlockedByBelt(False)
			Return False
		EndIf
	ElseIf kw == libs.zad_DeviousPlugAnal
		If IsChannelBlockedByBelt(True)
			Return False
		EndIf
	ElseIf kw == libs.zad_DeviousPiercingsNipple
		If IsBreastBlockedByBra()
			Return False
		EndIf
	EndIf
	Int src = 0
	Int playerCountBefore = PlayerRef.GetItemCount(akInvDev)
	If playerCountBefore <= 0
		src = 2
	EndIf
	; Pre-reserve ledger slot BEFORE LockDevice so Safeword/OOC mid-wait never leaks an untracked restraint!
	Int reservedSlot = -1
	If !IsAppliedDevice(akInvDev)
		reservedSlot = ReserveAppliedSlot(akInvDev, src, None)
		If reservedSlot < 0
			Return False
		EndIf
	EndIf
	If !CanContinueTamperEquip(aiExpectedEpoch, aiExpectedTamperToken)
		If reservedSlot >= 0
			ClearSlot(reservedSlot)
		EndIf
		Return False
	EndIf
	Bool locked = libs.LockDevice(PlayerRef, akInvDev, False)
	If CanContinueTamperEquip(aiExpectedEpoch, aiExpectedTamperToken)
		Utility.Wait(0.15)
	EndIf
	If c.SessionEpoch != aiExpectedEpoch
		If IsDeviceActuallyWorn(akInvDev, kw)
			SafeUnlockDevice(akInvDev, rend, kw, (src == 2), False)
			Utility.Wait(0.15)
		EndIf
		If reservedSlot >= 0
			If IsDeviceActuallyWorn(akInvDev, kw)
				_appliedState[reservedSlot] = 1
			Else
				If src == 2 && PlayerRef.GetItemCount(akInvDev) > playerCountBefore
					PlayerRef.RemoveItem(akInvDev, 1, True)
				EndIf
				ClearSlot(reservedSlot)
			EndIf
		EndIf
		Return False
	EndIf
	Bool current = CanContinueTamperEquip(aiExpectedEpoch, aiExpectedTamperToken)
	If (locked || !current) && IsDeviceActuallyWorn(akInvDev, kw)
		If reservedSlot >= 0
			_appliedState[reservedSlot] = 1
		EndIf
		Return current
	EndIf
	If reservedSlot >= 0
		If src == 2 && PlayerRef.GetItemCount(akInvDev) > playerCountBefore
			PlayerRef.RemoveItem(akInvDev, 1, True)
		EndIf
		ClearSlot(reservedSlot)
	EndIf
	Return False
EndFunction

Bool Function CanContinueTamperEquip(Int aiExpectedEpoch, Int aiExpectedTamperToken)
	Return aiExpectedTamperToken < 0 || Ctrl().GetDirector().IsTamperExecutionCurrent(aiExpectedEpoch, aiExpectedTamperToken)
EndFunction

Function ReEquipBatchByLayer(Armor[] akBatchDev, Keyword[] akBatchKw, Int aiBatchCount, Int aiLayer, Int aiExpectedEpoch, Int aiExpectedTamperToken)
	Int i = 0
	While i < aiBatchCount && CanContinueTamperEquip(aiExpectedEpoch, aiExpectedTamperToken)
		Armor dev = akBatchDev[i]
		If dev != None
			Armor rend = zadNativeFunctions.GetRenderDevice(dev)
			Int layer = 0
			If DeviceIsHeavy(dev, rend)
				layer = 2
			ElseIf DeviceIsChastity(dev, rend)
				layer = 1
			EndIf
			If layer == aiLayer
				ReEquipRemovedDevice(dev, akBatchKw[i], aiExpectedEpoch, aiExpectedTamperToken)
			EndIf
		EndIf
		i += 1
	EndWhile
EndFunction

Int Function EquipTamperHeavyTier(Int aiExpectedEpoch, Int aiExpectedTamperToken)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || !c.AllowHeavyBondage || (c.SessionMode == 1 && !c.TravelAllowHeavy)
		Return 0
	EndIf

	Int added = 0
	If EquipKeywordDeviceInternal(libs.zad_DeviousBondageMittens, "", False, False, True, False, aiExpectedEpoch, aiExpectedTamperToken)
		added += 1
	EndIf
	If EquipKeywordDeviceInternal(libs.zad_DeviousHeavyBondage, "", False, (c.Strategy == 2), True, True, aiExpectedEpoch, aiExpectedTamperToken)
		added += 1
	EndIf
	Return added
EndFunction

Int Function EquipTamperChastityTier(Int aiExpectedEpoch, Int aiExpectedTamperToken)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || c.Strategy != 2
		Return 0
	EndIf

	Int added = 0
	If EquipKeywordDeviceInternal(libs.zad_DeviousBelt, "full", False, True, False, False, aiExpectedEpoch, aiExpectedTamperToken)
		added += 1
	EndIf
	If EquipKeywordDeviceInternal(libs.zad_DeviousBra, "", False, True, False, False, aiExpectedEpoch, aiExpectedTamperToken)
		added += 1
	EndIf
	Return added
EndFunction

; 0=aborted, 1=reprimand, 2=added escalation gear, 3=disciplinary spank.
Int Function ResolveTamperBatch(Int aiTamperCount, Armor[] akBatchDev, Keyword[] akBatchKw, Int aiBatchCount, Int aiExpectedEpoch, Int aiExpectedTamperToken)
	DPTController c = Ctrl()
	If c.Libs == None || PlayerRef == None || !CanContinueTamperEquip(aiExpectedEpoch, aiExpectedTamperToken)
		Return 0
	EndIf
	Int strategy = c.Strategy
	ReEquipBatchByLayer(akBatchDev, akBatchKw, aiBatchCount, 0, aiExpectedEpoch, aiExpectedTamperToken)
	ReEquipBatchByLayer(akBatchDev, akBatchKw, aiBatchCount, 1, aiExpectedEpoch, aiExpectedTamperToken)

	Int chastityAdded = 0
	If strategy == 2 && aiTamperCount >= 3
		chastityAdded = EquipTamperChastityTier(aiExpectedEpoch, aiExpectedTamperToken)
	EndIf
	ReEquipBatchByLayer(akBatchDev, akBatchKw, aiBatchCount, 2, aiExpectedEpoch, aiExpectedTamperToken)
	If !CanContinueTamperEquip(aiExpectedEpoch, aiExpectedTamperToken)
		Return 0
	EndIf
	If aiTamperCount <= 1
		Return 1
	EndIf
	If strategy == 0
		Return 3
	EndIf

	Int heavyAdded = EquipTamperHeavyTier(aiExpectedEpoch, aiExpectedTamperToken)
	If aiTamperCount == 2 && heavyAdded == 0 && strategy == 2
		chastityAdded = EquipTamperChastityTier(aiExpectedEpoch, aiExpectedTamperToken)
	EndIf
	If !CanContinueTamperEquip(aiExpectedEpoch, aiExpectedTamperToken)
		Return 0
	EndIf
	If (aiTamperCount == 2 && (heavyAdded > 0 || chastityAdded > 0)) || (aiTamperCount == 3 && chastityAdded > 0)
		Return 2
	EndIf
	Return 3
EndFunction

; --- Purposeful Phase 2 Escalation Milestone Gear Upgrade (fixes #02: epoch-checked before every attempt!) ---
; Returns equipped tier: 2=Sensory, 3=Chastity, 4=Heavy, 0=Toy, 1=Light, -1=already outfitted
Int Function EquipPhase2EscalationGear(Int aiExpectedEpoch = -1)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	Int myEpoch = aiExpectedEpoch
	If myEpoch < 0
		myEpoch = c.SessionEpoch
	EndIf
	If libs == None || PlayerRef == None || c.SessionEpoch != myEpoch
		Return -1
	EndIf
	Int strat = c.Strategy
	Bool allowHeavy = c.AllowHeavyBondage && (c.SessionMode != 1 || c.TravelAllowHeavy)

	; 1. Strategy 0 (Tease & Flirt): Phase 2 brings out Sensory Deprivation (Gag/Blindfold) that was saved at opening!
	If strat == 0
		If c.SessionEpoch != myEpoch
			Return -1
		EndIf
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousGag)
			If EquipKeywordDevice(libs.zad_DeviousGag, "ring", False, False, False, True, myEpoch)
				Return 2
			EndIf
		EndIf
		If c.SessionEpoch != myEpoch
			Return -1
		EndIf
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousBlindfold)
			If EquipKeywordDevice(libs.zad_DeviousBlindfold, "", False, False, False, True, myEpoch)
				Return 2
			EndIf
		EndIf
		If c.SessionEpoch != myEpoch
			Return -1
		EndIf
		If allowHeavy && c.DomMood == 2 && !PlayerRef.WornHasKeyword(libs.zad_DeviousBondageMittens)
			If EquipKeywordDevice(libs.zad_DeviousBondageMittens, "", False, False, True, False, myEpoch)
				Return 4
			EndIf
		EndIf
		If c.SessionEpoch != myEpoch
			Return -1
		EndIf
		If EquipFromTier(0, myEpoch)
			Return 0
		EndIf
		Return -1
	EndIf

	; 2. Strategy 1 (Bound & Exposed): Complete sensory deprivation -> heavy/shackles -> remaining toys (NEVER chastity!)
	If strat == 1
		If c.SessionEpoch != myEpoch
			Return -1
		EndIf
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousBlindfold)
			If EquipKeywordDevice(libs.zad_DeviousBlindfold, "", False, False, False, True, myEpoch)
				Return 2
			EndIf
		EndIf
		If c.SessionEpoch != myEpoch
			Return -1
		EndIf
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousGag)
			If EquipKeywordDevice(libs.zad_DeviousGag, "", False, False, False, True, myEpoch)
				Return 2
			EndIf
		EndIf
		If allowHeavy && c.SessionEpoch == myEpoch
			If !PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage) && EquipKeywordDevice(libs.zad_DeviousHeavyBondage, "", False, False, True, True, myEpoch)
				Return 4
			EndIf
			If c.SessionEpoch == myEpoch && !PlayerRef.WornHasKeyword(libs.zad_DeviousAnkleShackles) && EquipKeywordDevice(libs.zad_DeviousAnkleShackles, "", False, False, True, False, myEpoch)
				Return 4
			EndIf
			If c.SessionEpoch == myEpoch && !PlayerRef.WornHasKeyword(libs.zad_DeviousBondageMittens) && EquipKeywordDevice(libs.zad_DeviousBondageMittens, "", False, False, True, False, myEpoch)
				Return 4
			EndIf
		EndIf
		If c.SessionEpoch == myEpoch && EquipFromTier(0, myEpoch)
			Return 0
		EndIf
		Return -1
	EndIf

	; 3. Strategy 2 (Chastity & Discipline): Ensure full chastity -> complete sensory -> add heavy restraints
	If c.SessionEpoch == myEpoch && !PlayerRef.WornHasKeyword(libs.zad_DeviousBelt) && EquipKeywordDevice(libs.zad_DeviousBelt, "full", False, True, False, False, myEpoch)
		Return 3
	EndIf
	If c.SessionEpoch == myEpoch && !PlayerRef.WornHasKeyword(libs.zad_DeviousBra) && EquipKeywordDevice(libs.zad_DeviousBra, "", False, True, False, False, myEpoch)
		Return 3
	EndIf
	If c.SessionEpoch == myEpoch && !PlayerRef.WornHasKeyword(libs.zad_DeviousGag) && EquipKeywordDevice(libs.zad_DeviousGag, "", False, False, False, True, myEpoch)
		Return 2
	EndIf
	If c.SessionEpoch == myEpoch && !PlayerRef.WornHasKeyword(libs.zad_DeviousBlindfold) && EquipKeywordDevice(libs.zad_DeviousBlindfold, "", False, False, False, True, myEpoch)
		Return 2
	EndIf
	If allowHeavy && c.SessionEpoch == myEpoch
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage) && EquipKeywordDevice(libs.zad_DeviousHeavyBondage, "", False, True, True, True, myEpoch)
			Return 4
		EndIf
		If c.SessionEpoch == myEpoch && !PlayerRef.WornHasKeyword(libs.zad_DeviousAnkleShackles) && EquipKeywordDevice(libs.zad_DeviousAnkleShackles, "", False, False, True, False, myEpoch)
			Return 4
		EndIf
	EndIf
	Return -1
EndFunction

; --- 4-Step Weighted Funnel ---
Int Function TryEquipWeightedDevice(Int aiPhase)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	DPTConfigLoader cfg = c.GetConfig()
	If libs == None
		Return -1
	EndIf

	String skey = c.GetStrategyKey()
	String pkey = "phase.tease."
	If aiPhase == 0
		pkey = "phase.setup."
	ElseIf aiPhase >= 2
		pkey = "phase.escalate."
	EndIf

	Float moodHarsh = cfg.GetStrategyFloat("mood.neutral.harsh", 1.0)
	If c.DomMood == 0
		moodHarsh = cfg.GetStrategyFloat("mood.pleased.harsh", 0.75)
	ElseIf c.DomMood == 2
		moodHarsh = cfg.GetStrategyFloat("mood.pressuring.harsh", 1.35)
	EndIf

	Float wToys = cfg.GetStrategyFloat(skey + ".toys", 1.0) * cfg.GetStrategyFloat(pkey + "toys", 1.0)
	Float wLight = cfg.GetStrategyFloat(skey + ".light", 1.0) * cfg.GetStrategyFloat(pkey + "light", 1.0)
	Float wSens = cfg.GetStrategyFloat(skey + ".sensory", 0.7) * cfg.GetStrategyFloat(pkey + "sensory", 1.0) * moodHarsh
	Float wChast = cfg.GetStrategyFloat(skey + ".chastity", 0.5) * cfg.GetStrategyFloat(pkey + "chastity", 1.0) * moodHarsh
	Float wHeavy = cfg.GetStrategyFloat(skey + ".heavy", 0.5) * cfg.GetStrategyFloat(pkey + "heavy", 1.0) * moodHarsh

	If !c.AllowHeavyBondage || (c.SessionMode == 1 && !c.TravelAllowHeavy)
		wHeavy = 0.0
	EndIf
	If c.Strategy == 1
		wChast = 0.0
	EndIf

	If PlayerRef.WornHasKeyword(libs.zad_DeviousPlugVaginal) && PlayerRef.WornHasKeyword(libs.zad_DeviousPlugAnal) && PlayerRef.WornHasKeyword(libs.zad_DeviousPiercingsNipple) && PlayerRef.WornHasKeyword(libs.zad_DeviousPiercingsVaginal)
		wToys = 0.0
	EndIf
	If PlayerRef.WornHasKeyword(libs.zad_DeviousBelt) && PlayerRef.WornHasKeyword(libs.zad_DeviousBra)
		wChast = 0.0
	EndIf
	If PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage)
		wHeavy = 0.0
	EndIf

	Float total = wToys + wLight + wSens + wChast + wHeavy
	If total <= 0.01
		Return -1
	EndIf

	Float roll = Utility.RandomFloat(0.0, total)
	If roll < wToys
		If EquipFromTier(0)
			Return 0
		EndIf
	ElseIf roll < (wToys + wLight)
		If EquipFromTier(1)
			Return 1
		EndIf
	ElseIf roll < (wToys + wLight + wSens)
		If EquipFromTier(2)
			Return 2
		EndIf
	ElseIf roll < (wToys + wLight + wSens + wChast)
		If EquipFromTier(3)
			Return 3
		EndIf
	Else
		If EquipFromTier(4)
			Return 4
		EndIf
	EndIf
	Return -1
EndFunction

Bool Function EquipFromTier(Int aiTier, Int aiExpectedEpoch = -1)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	Int myEpoch = aiExpectedEpoch
	If myEpoch < 0
		myEpoch = c.SessionEpoch
	EndIf
	If libs == None || c.SessionEpoch != myEpoch
		Return False
	EndIf

	If aiTier == 0
		If c.Strategy == 0
			Return EquipTeaseToy(myEpoch, True)
		EndIf
		Int r = Utility.RandomInt(0, 3)
		If r == 0 && !PlayerRef.WornHasKeyword(libs.zad_DeviousPlugVaginal)
			Return EquipKeywordDevice(libs.zad_DeviousPlugVaginal, "soulgem", False, False, False, False, myEpoch)
		ElseIf r == 1 && !PlayerRef.WornHasKeyword(libs.zad_DeviousPlugAnal)
			Return EquipKeywordDevice(libs.zad_DeviousPlugAnal, "soulgem", False, False, False, False, myEpoch)
		ElseIf r == 2 && !PlayerRef.WornHasKeyword(libs.zad_DeviousPiercingsNipple)
			Return EquipKeywordDevice(libs.zad_DeviousPiercingsNipple, "", False, False, False, False, myEpoch)
		ElseIf !PlayerRef.WornHasKeyword(libs.zad_DeviousPiercingsVaginal)
			Return EquipKeywordDevice(libs.zad_DeviousPiercingsVaginal, "", False, False, False, False, myEpoch)
		EndIf
		Return EquipKeywordDevice(libs.zad_DeviousPlugVaginal, "", False, False, False, False, myEpoch)
	ElseIf aiTier == 1
		Keyword[] lightKws = new Keyword[6]
		lightKws[0] = libs.zad_DeviousCollar
		lightKws[1] = libs.zad_DeviousArmCuffs
		lightKws[2] = libs.zad_DeviousLegCuffs
		lightKws[3] = libs.zad_DeviousCorset
		lightKws[4] = libs.zad_DeviousHarness
		lightKws[5] = libs.zad_DeviousBoots
		Int start = Utility.RandomInt(0, 5)
		Int tries = 0
		While tries < 6 && c.SessionEpoch == myEpoch
			Keyword kw = lightKws[(start + tries) % 6]
			If kw != None && !PlayerRef.WornHasKeyword(kw)
				If EquipKeywordDevice(kw, "", False, True, False, False, myEpoch)
					Return True
				EndIf
			EndIf
			tries += 1
		EndWhile
		Return False
	ElseIf aiTier == 2
		If Utility.RandomInt(0, 1) == 0 && !PlayerRef.WornHasKeyword(libs.zad_DeviousGag)
			If c.Strategy != 2 && Utility.RandomInt(0, 1) == 0
				Return EquipKeywordDevice(libs.zad_DeviousGag, "ring", False, False, False, True, myEpoch)
			EndIf
			Return EquipKeywordDevice(libs.zad_DeviousGag, "", False, False, False, True, myEpoch)
		ElseIf !PlayerRef.WornHasKeyword(libs.zad_DeviousBlindfold)
			Return EquipKeywordDevice(libs.zad_DeviousBlindfold, "", False, False, False, True, myEpoch)
		EndIf
		Return False
	ElseIf aiTier == 3
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousBelt)
			If c.Strategy == 2
				Return EquipKeywordDevice(libs.zad_DeviousBelt, "full", False, True, False, False, myEpoch)
			EndIf
			Return EquipKeywordDevice(libs.zad_DeviousBelt, "open", False, True, False, False, myEpoch)
		ElseIf !PlayerRef.WornHasKeyword(libs.zad_DeviousBra)
			Return EquipKeywordDevice(libs.zad_DeviousBra, "", False, True, False, False, myEpoch)
		EndIf
		Return False
	ElseIf aiTier == 4
		If !PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage)
			Return EquipKeywordDevice(libs.zad_DeviousHeavyBondage, "", False, True, True, True, myEpoch)
		ElseIf !PlayerRef.WornHasKeyword(libs.zad_DeviousBondageMittens)
			Return EquipKeywordDevice(libs.zad_DeviousBondageMittens, "", False, False, True, False, myEpoch)
		ElseIf !PlayerRef.WornHasKeyword(libs.zad_DeviousAnkleShackles)
			Return EquipKeywordDevice(libs.zad_DeviousAnkleShackles, "", False, False, True, False, myEpoch)
		EndIf
	EndIf
	Return False
EndFunction

; --- Lola-Style Safe Non-DD Outfit Undress / Restore ---
Bool Function UndressPlayerOutfit()
	EnsureArrays()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If !c.AutoUndress || libs == None
		Return False
	EndIf

	Int[] masks = new Int[4]
	masks[0] = 0x00000004
	masks[1] = 0x00000008
	masks[2] = 0x00000010
	masks[3] = 0x00000080

	Bool strippedAny = False
	Int i = 0
	While i < masks.Length
		Armor worn = PlayerRef.GetWornForm(masks[i]) as Armor
		If worn != None && !worn.HasKeyword(libs.zad_Lockable) && !worn.HasKeyword(libs.zad_InventoryDevice) && !worn.HasKeyword(libs.zad_QuestItem)
			If _strippedCount < 8
				_strippedArmor[_strippedCount] = worn
				_strippedCount += 1
			EndIf
			PlayerRef.UnequipItem(worn, False, True)
			strippedAny = True
		EndIf
		i += 1
	EndWhile
	Return strippedAny
EndFunction

Function RestoreStrippedArmor()
	EnsureArrays()
	Int i = 0
	While i < _strippedCount
		Armor a = _strippedArmor[i]
		If a != None && PlayerRef.GetItemCount(a) > 0
			PlayerRef.EquipItem(a, False, True)
		EndIf
		_strippedArmor[i] = None
		i += 1
	EndWhile
	_strippedCount = 0
EndFunction

; --- Verified Unlock + Separate Pending-Return Transfer (fixes R07!) ---
Bool Function TryReturnPendingSlot(Int aiSlot)
	EnsureArrays()
	Armor dev = _appliedDevices[aiSlot]
	If dev == None || _appliedState[aiSlot] != 2
		Return True
	EndIf
	Actor lender = _appliedOwnerDom[aiSlot]
	If lender == None
		; No valid lender recorded -> preserve item in player inventory, clear slot
		ClearSlot(aiSlot)
		Return True
	EndIf
	If lender.IsDead() || lender.IsDisabled()
		; Keep pending until lender recovers/re-enables!
		Return False
	EndIf
	Int pBefore = PlayerRef.GetItemCount(dev)
	If pBefore <= 0
		; Temporarily absent from player inventory -> keep pending instead of clearing!
		Return False
	EndIf
	Int lBefore = lender.GetItemCount(dev)
	PlayerRef.RemoveItem(dev, 1, True, lender)
	If PlayerRef.GetItemCount(dev) < pBefore && lender.GetItemCount(dev) > lBefore
		ClearSlot(aiSlot)
		Return True
	EndIf
	Return False
EndFunction

Function RetryPendingReturns()
	EnsureArrays()
	Int i = 0
	While i < _appliedCount
		If _appliedDevices[i] != None && _appliedState[i] == 2
			TryReturnPendingSlot(i)
		EndIf
		i += 1
	EndWhile
EndFunction

Function UnlockSpecificAppliedDevice(Armor akDev)
	EnsureArrays()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If akDev == None || libs == None
		Return
	EndIf
	Int i = 0
	While i < _appliedCount
		If _appliedDevices[i] == akDev && _appliedState[i] != 0
			UnlockAppliedSlot(i)
			Return
		EndIf
		i += 1
	EndWhile
EndFunction

Bool Function UnlockAppliedSlot(Int aiSlot)
	EnsureArrays()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	Armor dev = _appliedDevices[aiSlot]
	If dev == None || _appliedState[aiSlot] == 0 || libs == None
		Return True
	EndIf

	; Already unlocked and waiting for lender return -> retry return!
	If _appliedState[aiSlot] == 2
		Return TryReturnPendingSlot(aiSlot)
	EndIf

	Int src = _appliedSource[aiSlot]
	Bool destroyIt = (src == 2) ; ONLY destroy ModSpawned copies!
	Keyword slotKw = zadNativeFunctions.GetPropertyForm(dev, "zad_DeviousDevice") as Keyword
	Armor rend = zadNativeFunctions.GetRenderDevice(dev)

	If IsDeviceActuallyWorn(dev, slotKw)
		SafeUnlockDevice(dev, rend, slotKw, destroyIt, False)
		Utility.Wait(0.15)
	ElseIf destroyIt && PlayerRef.GetItemCount(dev) > 0
		PlayerRef.RemoveItem(dev, 1, True)
	EndIf

	; Verify unlock actually succeeded on rendered/slot device before advancing state!
	If IsDeviceActuallyWorn(dev, slotKw)
		Return False
	EndIf

	If src == 1
		; Transition to UnlockedPendingReturn and verify both-sides inventory transfer!
		_appliedState[aiSlot] = 2
		Return TryReturnPendingSlot(aiSlot)
	EndIf

	ClearSlot(aiSlot)
	Return True
EndFunction

Function UnlockAllAppliedDevices()
	EnsureArrays()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None
		Return
	EndIf
	; Pass 0: outer layers (Belt/Bra/Heavy/Suit/Corset/Mittens/Shackles); Pass 1: inner layers + pending returns
	Int pass = 0
	While pass < 2
		Int i = _appliedCount - 1
		While i >= 0
			Armor dev = _appliedDevices[i]
			If dev != None && _appliedState[i] != 0
				Armor rend = zadNativeFunctions.GetRenderDevice(dev)
				Bool isOuter = DeviceIsChastity(dev, rend) || DeviceIsHeavy(dev, rend) || DeviceHasKW(dev, rend, libs.zad_DeviousSuit) || DeviceHasKW(dev, rend, libs.zad_DeviousCorset)
				If (pass == 0 && isOuter) || (pass == 1 && !isOuter)
					UnlockAppliedSlot(i)
				EndIf
			EndIf
			i -= 1
		EndWhile
		pass += 1
	EndWhile
	RetryPendingReturns()
EndFunction

; --- Helper: Retryable Lift / Relock of Blocking Belt & Bra (fixes R08) ---
Bool Function LiftBlockingBelt()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None
		Return False
	EndIf
	If !PlayerRef.WornHasKeyword(libs.zad_DeviousBelt)
		Return True
	EndIf
	Armor belt = GetWornDeviceAny(libs.zad_DeviousBelt)
	If belt == None || belt.HasKeyword(libs.zad_QuestItem)
		Return False
	EndIf
	Armor rend = zadNativeFunctions.GetRenderDevice(belt)
	Keyword beltKw = zadNativeFunctions.GetPropertyForm(belt, "zad_DeviousDevice", libs.zad_DeviousBelt) as Keyword
	If beltKw == None
		beltKw = libs.zad_DeviousBelt
	EndIf
	If SafeUnlockDevice(belt, rend, beltKw, False, False)
		Utility.Wait(0.35)
		If !IsDeviceActuallyWorn(belt, beltKw)
			_pendingRelockBelt = belt
			Return True
		EndIf
	EndIf
	Return False
EndFunction

Bool Function LiftBlockingBra()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None
		Return False
	EndIf
	If !IsBreastBlockedByBra()
		Return True
	EndIf
	Armor bra = GetWornDeviceAny(libs.zad_DeviousBra)
	If bra == None || bra.HasKeyword(libs.zad_QuestItem)
		Return False
	EndIf
	Armor rend = zadNativeFunctions.GetRenderDevice(bra)
	Keyword braKw = zadNativeFunctions.GetPropertyForm(bra, "zad_DeviousDevice", libs.zad_DeviousBra) as Keyword
	If braKw == None
		braKw = libs.zad_DeviousBra
	EndIf
	If SafeUnlockDevice(bra, rend, braKw, False, False)
		Utility.Wait(0.35)
		If !IsDeviceActuallyWorn(bra, braKw)
			_pendingRelockBra = bra
			Return True
		EndIf
	EndIf
	Return False
EndFunction

Function RelockPendingOuterLayers()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None
		Return
	EndIf
	If _pendingRelockBra != None
		If IsDeviceActuallyWorn(_pendingRelockBra, libs.zad_DeviousBra)
			_pendingRelockBra = None
		ElseIf PlayerRef.GetItemCount(_pendingRelockBra) > 0
			Utility.Wait(0.25)
			If libs.LockDevice(PlayerRef, _pendingRelockBra, False)
				Utility.Wait(0.15)
				If IsDeviceActuallyWorn(_pendingRelockBra, libs.zad_DeviousBra)
					_pendingRelockBra = None
				EndIf
			EndIf
		EndIf
	EndIf
	If _pendingRelockBelt != None
		If IsDeviceActuallyWorn(_pendingRelockBelt, libs.zad_DeviousBelt)
			_pendingRelockBelt = None
		ElseIf PlayerRef.GetItemCount(_pendingRelockBelt) > 0
			Utility.Wait(0.25)
			If libs.LockDevice(PlayerRef, _pendingRelockBelt, False)
				Utility.Wait(0.15)
				If IsDeviceActuallyWorn(_pendingRelockBelt, libs.zad_DeviousBelt)
					_pendingRelockBelt = None
				EndIf
			EndIf
		EndIf
	EndIf
EndFunction

; --- Punishment 1: Black Soul Gem Plug Swap (verified & lossless recovery, fixes R07/R08/#10) ---
Bool Function ApplyBlackSoulGemDenialPlug()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || _denialSwapActive
		Return False
	EndIf

	If IsChannelBlockedByBelt(False)
		If !LiftBlockingBelt()
			Return False
		EndIf
	EndIf

	Armor blackPlug = None
	If Game.GetModByName("Devious Devices - Expansion.esm") != 255
		blackPlug = Game.GetFormFromFile(0x00014914, "Devious Devices - Expansion.esm") as Armor
	EndIf
	If blackPlug == None
		blackPlug = libs.plugSoulgemVag
	EndIf
	If blackPlug == None
		RelockPendingOuterLayers()
		Return False
	EndIf

	Armor prevPlug = GetWornDeviceAny(libs.zad_DeviousPlugVaginal)
	If prevPlug != None && prevPlug.HasKeyword(libs.zad_QuestItem)
		RelockPendingOuterLayers()
		Return False
	EndIf

	_savedDenialPlug = prevPlug
	_appliedDenialPlug = None
	_denialPlugWasModSpawned = False
	If prevPlug != None
		Armor prevRend = zadNativeFunctions.GetRenderDevice(prevPlug)
		SafeUnlockDevice(prevPlug, prevRend, libs.zad_DeviousPlugVaginal, False, False)
		Utility.Wait(0.25)
		If !IsDeviceActuallyWorn(prevPlug, libs.zad_DeviousPlugVaginal)
			_denialSwapActive = True
		EndIf
	EndIf

	Bool wasSpawned = (PlayerRef.GetItemCount(blackPlug) == 0)
	Bool ok = libs.LockDevice(PlayerRef, blackPlug, False)
	Utility.Wait(0.15)
	If ok && IsDeviceActuallyWorn(blackPlug, libs.zad_DeviousPlugVaginal)
		_appliedDenialPlug = blackPlug
		_denialPlugWasModSpawned = wasSpawned
		_denialSwapActive = True
	Else
		ok = False
		; Fixes #10: ONLY clear saved backup after confirming previous plug is actually worn again!
		Bool prevBack = (prevPlug == None) || IsDeviceActuallyWorn(prevPlug, libs.zad_DeviousPlugVaginal)
		If !prevBack && prevPlug != None && PlayerRef.GetItemCount(prevPlug) > 0
			libs.LockDevice(PlayerRef, prevPlug, False)
			Utility.Wait(0.15)
			prevBack = IsDeviceActuallyWorn(prevPlug, libs.zad_DeviousPlugVaginal)
		EndIf
		If prevBack
			_savedDenialPlug = None
			_denialSwapActive = False
		Else
			_denialSwapActive = True
		EndIf
	EndIf

	RelockPendingOuterLayers()
	Return ok
EndFunction

Bool Function RestoreDenialPlug()
	If !_denialSwapActive
		RelockPendingOuterLayers()
		Return True
	EndIf
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None
		Return False
	EndIf

	If IsChannelBlockedByBelt(False)
		If !LiftBlockingBelt()
			Return False
		EndIf
	EndIf

	Bool removedOk = True
	If _appliedDenialPlug != None && IsDeviceActuallyWorn(_appliedDenialPlug, libs.zad_DeviousPlugVaginal)
		Armor appRend = zadNativeFunctions.GetRenderDevice(_appliedDenialPlug)
		SafeUnlockDevice(_appliedDenialPlug, appRend, libs.zad_DeviousPlugVaginal, _denialPlugWasModSpawned, False)
		Utility.Wait(0.25)
		removedOk = !IsDeviceActuallyWorn(_appliedDenialPlug, libs.zad_DeviousPlugVaginal)
	EndIf

	Bool restoredOk = True
	If removedOk && _savedDenialPlug != None
		If IsDeviceActuallyWorn(_savedDenialPlug, libs.zad_DeviousPlugVaginal)
			restoredOk = True
		ElseIf PlayerRef.GetItemCount(_savedDenialPlug) > 0
			libs.LockDevice(PlayerRef, _savedDenialPlug, False)
			Utility.Wait(0.15)
			restoredOk = IsDeviceActuallyWorn(_savedDenialPlug, libs.zad_DeviousPlugVaginal)
		Else
			; Temporarily absent from player inventory -> keep backup pending for OOC/reload retry!
			restoredOk = False
		EndIf
	EndIf

	RelockPendingOuterLayers()

	; Fixes R08 & #10: clear backup ONLY after verifying actual worn state!
	If removedOk && restoredOk
		_denialSwapActive = False
		_savedDenialPlug = None
		_appliedDenialPlug = None
		_denialPlugWasModSpawned = False
		Return True
	EndIf
	Return False
EndFunction

; --- Punishment 2: 4-Slot Top-Tier Soul Gem Overload Swap (verified & lossless, fixes R07/R08/#10) ---
Bool Function ApplyForcedOverloadToys()
	EnsureArrays()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || _overloadSwapActive
		Return False
	EndIf

	LiftBlockingBelt()
	LiftBlockingBra()

	Keyword[] kws = new Keyword[4]
	kws[0] = libs.zad_DeviousPlugVaginal
	kws[1] = libs.zad_DeviousPlugAnal
	kws[2] = libs.zad_DeviousPiercingsVaginal
	kws[3] = libs.zad_DeviousPiercingsNipple

	Armor[] topToys = new Armor[4]
	topToys[0] = libs.plugSoulgemVag
	topToys[1] = libs.plugSoulgemAn
	topToys[2] = libs.piercingVSoul
	topToys[3] = libs.piercingNSoul

	Bool swappedAny = False
	Bool needsRestore = False
	Int i = 0
	While i < 4
		_savedOverloadToys[i] = None
		_appliedOverloadToys[i] = None
		_overloadWasModSpawned[i] = False
		If topToys[i] != None
			Armor cur = GetWornDeviceAny(kws[i])
			If cur == None || !cur.HasKeyword(libs.zad_QuestItem)
				If cur != topToys[i]
					Bool slotClear = True
					If cur != None
						Armor curRend = zadNativeFunctions.GetRenderDevice(cur)
						SafeUnlockDevice(cur, curRend, kws[i], False, False)
						Utility.Wait(0.2)
						slotClear = !IsDeviceActuallyWorn(cur, kws[i])
					EndIf
					If slotClear
						Bool spawned = (PlayerRef.GetItemCount(topToys[i]) == 0)
						If libs.LockDevice(PlayerRef, topToys[i], False)
							Utility.Wait(0.15)
						EndIf
						If IsDeviceActuallyWorn(topToys[i], kws[i])
							_savedOverloadToys[i] = cur
							_appliedOverloadToys[i] = topToys[i]
							_overloadWasModSpawned[i] = spawned
							swappedAny = True
							needsRestore = True
						ElseIf cur != None
							; Fixes #10: verify cur is actually relocked; otherwise preserve _savedOverloadToys[i] for retry!
							Bool curBack = False
							If PlayerRef.GetItemCount(cur) > 0
								libs.LockDevice(PlayerRef, cur, False)
								Utility.Wait(0.15)
								curBack = IsDeviceActuallyWorn(cur, kws[i])
							EndIf
							If !curBack
								_savedOverloadToys[i] = cur
								needsRestore = True
							EndIf
						EndIf
					EndIf
				EndIf
			EndIf
		EndIf
		i += 1
	EndWhile

	RelockPendingOuterLayers()
	If needsRestore
		_overloadSwapActive = True
	EndIf
	Return swappedAny || HasVibratingDevice()
EndFunction

Bool Function RestoreOverloadToys()
	EnsureArrays()
	If !_overloadSwapActive
		RelockPendingOuterLayers()
		Return True
	EndIf
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None
		Return False
	EndIf

	LiftBlockingBelt()
	LiftBlockingBra()

	Keyword[] kws = new Keyword[4]
	kws[0] = libs.zad_DeviousPlugVaginal
	kws[1] = libs.zad_DeviousPlugAnal
	kws[2] = libs.zad_DeviousPiercingsVaginal
	kws[3] = libs.zad_DeviousPiercingsNipple

	Bool allRestored = True
	Int i = 0
	While i < 4
		Armor applied = _appliedOverloadToys[i]
		Armor saved = _savedOverloadToys[i]
		Bool slotOk = True
		If applied != None && IsDeviceActuallyWorn(applied, kws[i])
			Armor appRend = zadNativeFunctions.GetRenderDevice(applied)
			SafeUnlockDevice(applied, appRend, kws[i], _overloadWasModSpawned[i], False)
			Utility.Wait(0.2)
			slotOk = !IsDeviceActuallyWorn(applied, kws[i])
		EndIf
		If slotOk && saved != None
			If IsDeviceActuallyWorn(saved, kws[i])
				slotOk = True
			ElseIf PlayerRef.GetItemCount(saved) > 0
				libs.LockDevice(PlayerRef, saved, False)
				Utility.Wait(0.15)
				slotOk = IsDeviceActuallyWorn(saved, kws[i])
			Else
				; Temporarily absent from inventory -> keep backup pending for OOC/reload retry!
				slotOk = False
			EndIf
		EndIf
		If slotOk
			_appliedOverloadToys[i] = None
			_savedOverloadToys[i] = None
			_overloadWasModSpawned[i] = False
		Else
			allRestored = False
		EndIf
		i += 1
	EndWhile

	RelockPendingOuterLayers()
	; Fixes R08 & #10: clear flag ONLY when every swapped slot is verified restored!
	If allRestored
		_overloadSwapActive = False
	EndIf
	Return allRestored
EndFunction

Function RestorePunishmentSwaps()
	RestoreDenialPlug()
	RestoreOverloadToys()
	RelockPendingOuterLayers()
EndFunction

; --- Punishment 3 / Escape: Safe-Interior Contraption Spawn & True Seal Lock (fixes R14) ---
Bool Function IsInSafeInterior()
	If !PlayerRef.IsInInterior() || PlayerRef.IsInCombat()
		Return False
	EndIf
	Location loc = PlayerRef.GetCurrentLocation()
	If loc == None
		Return False
	EndIf
	Keyword kwHouse = Game.GetFormFromFile(0x000FC1A3, "Skyrim.esm") as Keyword
	Keyword kwInn = Game.GetFormFromFile(0x0001CB87, "Skyrim.esm") as Keyword
	If (kwHouse != None && loc.HasKeyword(kwHouse)) || (kwInn != None && loc.HasKeyword(kwInn))
		Return True
	EndIf
	Return False
EndFunction

Function TryCleanupTempContraption()
	DPTController c = Ctrl()
	zadcLibs cl = c.CLibs
	If _activeContraption == None || !_isTempContraption
		Return
	EndIf
	; Fixes R14: NEVER delete a temp contraption if Player OR ANY NPC is currently occupying it!
	If cl != None
		If cl.GetDevice(PlayerRef) == _activeContraption || cl.GetUser(_activeContraption) != None
			Return
		EndIf
	EndIf
	_activeContraption.Disable()
	_activeContraption.Delete()
	_activeContraption = None
	_isTempContraption = False
EndFunction

Bool Function LockIntoSafeContraption(Bool abSealedPunishment)
	DPTController c = Ctrl()
	zadcLibs cl = c.CLibs
	; Fixes R14: enforce safe interior check for BOTH existing furniture reuse AND temp spawn!
	If !c.AllowContraption || cl == None || !cl.IsValidActor(PlayerRef) || !IsInSafeInterior()
		Return False
	EndIf

	; Clean up any previously lingering unoccupied temp contraption first
	TryCleanupTempContraption()

	ObjectReference furn = cl.GetClosestFurnitureDevice()
	Bool spawned = False
	If furn != None
		If PlayerRef.GetDistance(furn) > 512.0 || cl.GetUser(furn) != None
			furn = None
		EndIf
	EndIf

	If furn == None
		Activator[] pool = new Activator[4]
		pool[0] = cl.zadc_Pillory
		pool[1] = cl.zadc_xcross
		pool[2] = cl.zadc_BondagePole
		pool[3] = cl.zadc_WoodenHorse
		Activator act = pool[Utility.RandomInt(0, 3)]
		If act == None
			act = cl.zadc_Pillory
		EndIf
		If act == None
			Return False
		EndIf
		furn = cl.BobTheBuilder(act, PlayerRef)
		If furn == None
			Return False
		EndIf
		spawned = True
		zadcFurnitureScript fsNew = furn as zadcFurnitureScript
		If fsNew != None
			fsNew.CanBePickedUp = False
		EndIf
	EndIf

	zadcFurnitureScript fs = furn as zadcFurnitureScript
	_contraptionEscapeSaved = False
	If fs != None && abSealedPunishment
		_origBaseEscape = fs.BaseEscapeChance
		_origLockPickEscape = fs.LockPickEscapeChance
		_origBreakEscape = fs.BreakDeviceEscapeChance
		_origDisableManip = fs.DisableLockManipulation
		_contraptionEscapeSaved = True
		fs.BaseEscapeChance = 0.0
		fs.LockPickEscapeChance = 0.0
		fs.BreakDeviceEscapeChance = 0.0
		fs.DisableLockManipulation = True
	EndIf

	If cl.LockActor(PlayerRef, furn)
		_activeContraption = furn
		_isTempContraption = spawned
		Return True
	EndIf

	If fs != None && _contraptionEscapeSaved
		fs.BaseEscapeChance = _origBaseEscape
		fs.LockPickEscapeChance = _origLockPickEscape
		fs.BreakDeviceEscapeChance = _origBreakEscape
		fs.DisableLockManipulation = _origDisableManip
		_contraptionEscapeSaved = False
	EndIf
	If spawned && furn != None && cl.GetUser(furn) == None
		furn.Disable()
		furn.Delete()
	EndIf
	Return False
EndFunction

Function ReleaseContraption(Bool abDestroyTemp)
	DPTController c = Ctrl()
	zadcLibs cl = c.CLibs
	; ONLY unlock if PlayerRef is in OUR tracked contraption! Never unlock external quests' furniture!
	If _activeContraption == None
		Return
	EndIf
	If cl != None && cl.GetDevice(PlayerRef) == _activeContraption
		_wildcardActive = True
		_wildcardStartReal = Utility.GetCurrentRealTime()
		_wildcardDur = 4.0
		cl.UnlockActor(PlayerRef)
		Utility.Wait(0.6)
		_wildcardActive = True
		_wildcardStartReal = Utility.GetCurrentRealTime()
		_wildcardDur = 3.0
	EndIf

	; Verify player is actually unlocked before restoring/clearing!
	If cl != None && cl.GetDevice(PlayerRef) == _activeContraption
		Return
	EndIf

	zadcFurnitureScript fs = _activeContraption as zadcFurnitureScript
	If fs != None && _contraptionEscapeSaved
		fs.BaseEscapeChance = _origBaseEscape
		fs.LockPickEscapeChance = _origLockPickEscape
		fs.BreakDeviceEscapeChance = _origBreakEscape
		fs.DisableLockManipulation = _origDisableManip
		_contraptionEscapeSaved = False
	EndIf

	If _isTempContraption
		If abDestroyTemp
			; Fixes R14: only delete if GetUser confirms NO ONE (player or NPC) occupies it!
			TryCleanupTempContraption()
		EndIf
	Else
		_activeContraption = None
	EndIf
EndFunction

; --- Check whether a device has a genuine escape path once hands are free ---
; Returns: 1 = escapable, -3 = lockpick-only & player truly has 0 lockpicks (even in DD TheSafe), -1 = genuinely non-escapable
Int Function CheckDeviceEscapableState(Armor akDev)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If akDev == None || libs == None || PlayerRef == None
		Return -1
	EndIf
	Armor rend = zadNativeFunctions.GetRenderDevice(akDev)
	If DeviceHasKW(akDev, rend, libs.zad_QuestItem) || DeviceHasKW(akDev, rend, libs.zad_BlockGeneric) || DeviceHasKW(akDev, rend, libs.zad_EffectEdgeOnly)
		Return -1
	EndIf
	Keyword primaryKw = zadNativeFunctions.GetPropertyForm(akDev, "zad_DeviousDevice", None) as Keyword
	Bool isVagPlug = (primaryKw == libs.zad_DeviousPlugVaginal) || DeviceHasKW(akDev, rend, libs.zad_DeviousPlugVaginal)
	Bool isAnalPlug = (primaryKw == libs.zad_DeviousPlugAnal) || DeviceHasKW(akDev, rend, libs.zad_DeviousPlugAnal)
	If (isVagPlug || isAnalPlug) && zadNativeFunctions.GetPropertyForm(akDev, "deviceKey", None) == None
		Return 1
	EndIf
	Float baseEsc = zadNativeFunctions.GetPropertyFloat(akDev, "BaseEscapeChance", 0.0)
	If baseEsc > 0.0
		Return 1
	EndIf
	Float cutEsc = zadNativeFunctions.GetPropertyFloat(akDev, "CutDeviceEscapeChance", 0.0)
	If cutEsc > 0.0
		Return 1
	EndIf
	Bool manipBlocked = zadNativeFunctions.GetPropertyBool(akDev, "DisableLockManipulation", False)
	Float pickEsc = zadNativeFunctions.GetPropertyFloat(akDev, "LockPickEscapeChance", 0.0)
	Bool allowPick = zadNativeFunctions.GetPropertyBool(akDev, "AllowLockPick", True)
	If !manipBlocked && pickEsc > 0.0 && allowPick
		If GetEffectiveLockpickCount() > 0
			Return 1
		EndIf
		Return -3
	EndIf
	Return -1
EndFunction

Bool Function IsDeviceEscapableWhenHandsFree(Armor akDev)
	Return CheckDeviceEscapableState(akDev) == 1
EndFunction

; --- Exact DD Vibrator Keyword Check (mirrors Devious Mechanics Equipment.cpp 8 vibrating keywords) ---
Bool Function ArmorOrEnchHasKW(Armor akArm, Keyword akKw)
	If akArm == None || akKw == None
		Return False
	EndIf
	If akArm.HasKeyword(akKw)
		Return True
	EndIf
	Enchantment ench = akArm.GetEnchantment()
	If ench != None
		Int n = ench.GetNumEffects()
		Int i = 0
		While i < n
			MagicEffect me = ench.GetNthEffectMagicEffect(i)
			If me != None && me.HasKeyword(akKw)
				Return True
			EndIf
			i += 1
		EndWhile
	EndIf
	Return False
EndFunction

Bool Function IsArmorVibratingToy(Armor akInv)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If akInv == None || libs == None
		Return False
	EndIf
	If akInv == libs.plugSoulgemVag || akInv == libs.plugSoulgemAn || akInv == libs.piercingVSoul || akInv == libs.piercingNSoul
		Return True
	EndIf
	Armor rend = zadNativeFunctions.GetRenderDevice(akInv)
	Keyword[] vkws = new Keyword[8]
	vkws[0] = libs.zad_EffectVibratingVeryStrong
	vkws[1] = libs.zad_EffectVibratingStrong
	vkws[2] = libs.zad_EffectVibrating
	vkws[3] = libs.zad_EffectVibratingWeak
	vkws[4] = libs.zad_EffectVibratingVeryWeak
	vkws[5] = libs.zad_EffectVibratingRandom
	vkws[6] = libs.zad_EffectVibrateOnSpellCast
	vkws[7] = libs.zad_EffectChaosPlug
	Int i = 0
	While i < 8
		If vkws[i] != None
			If ArmorOrEnchHasKW(akInv, vkws[i]) || ArmorOrEnchHasKW(rend, vkws[i])
				Return True
			EndIf
		EndIf
		i += 1
	EndWhile
	Return False
EndFunction

Bool Function HasBlockingChastityForWagerTargets(Armor[] akTargets, Int aiCount)
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || PlayerRef == None || aiCount <= 0
		Return False
	EndIf
	Bool blockVag = IsChannelBlockedByBelt(False)
	Bool blockAnal = IsChannelBlockedByBelt(True)
	Bool blockBreast = IsBreastBlockedByBra()
	If !blockVag && !blockAnal && !blockBreast
		Return False
	EndIf
	Int i = 0
	While i < aiCount
		Armor a = akTargets[i]
		If a != None
			Armor r = zadNativeFunctions.GetRenderDevice(a)
			If blockVag && (DeviceHasKW(a, r, libs.zad_DeviousPlugVaginal) || DeviceHasKW(a, r, libs.zad_DeviousPiercingsVaginal))
				Return True
			EndIf
			If blockAnal && DeviceHasKW(a, r, libs.zad_DeviousPlugAnal)
				Return True
			EndIf
			If blockBreast && DeviceHasKW(a, r, libs.zad_DeviousPiercingsNipple)
				Return True
			EndIf
		EndIf
		i += 1
	EndWhile
	Return False
EndFunction

; Returns: 0 = all worn wager gear escapable, -1 = genuinely non-escapable restraint, -3 = needs lockpicks (even counting DD TheSafe)
Int Function GetWornWagerDeadlockCode()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || PlayerRef == None
		Return -1
	EndIf
	Bool missingPicks = False
	If PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage)
		Armor heavy = GetWornDeviceAny(libs.zad_DeviousHeavyBondage)
		Int stH = CheckDeviceEscapableState(heavy)
		If stH == -1
			Return -1
		ElseIf stH == -3
			missingPicks = True
		EndIf
	EndIf
	If PlayerRef.WornHasKeyword(libs.zad_DeviousBondageMittens)
		Armor mit = GetWornDeviceAny(libs.zad_DeviousBondageMittens)
		Int stM = CheckDeviceEscapableState(mit)
		If stM == -1
			Return -1
		ElseIf stM == -3
			missingPicks = True
		EndIf
	EndIf
	If PlayerRef.WornHasKeyword(libs.zad_DeviousBelt) && (IsChannelBlockedByBelt(False) || IsChannelBlockedByBelt(True))
		Armor belt = GetWornDeviceAny(libs.zad_DeviousBelt)
		Int stB = CheckDeviceEscapableState(belt)
		If stB == -1
			Return -1
		ElseIf stB == -3
			missingPicks = True
		EndIf
	EndIf
	If IsBreastBlockedByBra()
		Armor bra = GetWornDeviceAny(libs.zad_DeviousBra)
		Int stBr = CheckDeviceEscapableState(bra)
		If stBr == -1
			Return -1
		ElseIf stBr == -3
			missingPicks = True
		EndIf
	EndIf
	Keyword[] toyKws = new Keyword[4]
	toyKws[0] = libs.zad_DeviousPlugVaginal
	toyKws[1] = libs.zad_DeviousPlugAnal
	toyKws[2] = libs.zad_DeviousPiercingsVaginal
	toyKws[3] = libs.zad_DeviousPiercingsNipple
	Int i = 0
	While i < 4
		If PlayerRef.WornHasKeyword(toyKws[i])
			Armor toy = GetWornDeviceAny(toyKws[i])
			If toy != None && IsArmorVibratingToy(toy)
				Int stT = CheckDeviceEscapableState(toy)
				If stT == -1
					Return -1
				ElseIf stT == -3
					missingPicks = True
				EndIf
			EndIf
		EndIf
		i += 1
	EndWhile
	If missingPicks
		Return -3
	EndIf
	Return 0
EndFunction

Bool Function HasDeadlockedWornWagerGear()
	Return GetWornWagerDeadlockCode() != 0
EndFunction

; --- Unified Pre-flight Check (0 = OK, -1 = non-escapable restraint, -2 = no eligible obstacle, -3 = needs lockpicks) ---
Int Function CheckEscapeWagerEligibility()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None || PlayerRef == None
		Return -2
	EndIf
	Int dlCode = GetWornWagerDeadlockCode()
	If dlCode != 0
		Return dlCode
	EndIf
	Bool hasWornObstacle = PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage) || PlayerRef.WornHasKeyword(libs.zad_DeviousBondageMittens) || IsChannelBlockedByBelt(False) || IsChannelBlockedByBelt(True) || IsBreastBlockedByBra()
	Bool allowHeavy = c.AllowHeavyBondage && (c.SessionMode != 1 || c.TravelAllowHeavy)
	Bool allowChastity = (c.Strategy != 1)
	If !hasWornObstacle
		If !allowHeavy && !allowChastity
			Return -2
		EndIf
		If !allowHeavy && allowChastity && GetEffectiveLockpickCount() <= 0
			Return -3
		EndIf
	EndIf
	Return 0
EndFunction

; --- Pre-flight check so Director skips Escape Wager if worn obstacles are deadlocked, lack lockpicks, or all 3 obstacles are blocked ---
Bool Function CanStartEscapeWager()
	Return CheckEscapeWagerEligibility() == 0
EndFunction

Bool Function RestoreEscapeWagerSwaps()
	EnsureArrays()
	If !_wagerSwapActive
		RelockPendingOuterLayers()
		Return True
	EndIf
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	If libs == None
		Return False
	EndIf

	Keyword[] kws = new Keyword[4]
	kws[0] = libs.zad_DeviousPlugVaginal
	kws[1] = libs.zad_DeviousPlugAnal
	kws[2] = libs.zad_DeviousPiercingsVaginal
	kws[3] = libs.zad_DeviousPiercingsNipple

	Bool needBeltLift = False
	Bool needBraLift = False
	Int k = 0
	While k < 4
		If _wagerSavedToys[k] != None || (_wagerAppliedToys[k] != None && IsDeviceActuallyWorn(_wagerAppliedToys[k], kws[k]))
			If k == 0 || k == 2
				If IsChannelBlockedByBelt(False)
					needBeltLift = True
				EndIf
			ElseIf k == 1
				If IsChannelBlockedByBelt(True)
					needBeltLift = True
				EndIf
			ElseIf k == 3
				If IsBreastBlockedByBra()
					needBraLift = True
				EndIf
			EndIf
		EndIf
		k += 1
	EndWhile
	If needBeltLift
		LiftBlockingBelt()
	EndIf
	If needBraLift
		LiftBlockingBra()
	EndIf

	Bool allRestored = True
	Int i = 0
	While i < 4
		Armor applied = _wagerAppliedToys[i]
		Armor saved = _wagerSavedToys[i]
		Bool slotOk = True
		If applied != None
			If IsDeviceActuallyWorn(applied, kws[i])
				Armor appRend = zadNativeFunctions.GetRenderDevice(applied)
				SafeUnlockDevice(applied, appRend, kws[i], _wagerWasModSpawned[i], False)
				Utility.Wait(0.2)
				slotOk = !IsDeviceActuallyWorn(applied, kws[i])
			ElseIf _wagerWasModSpawned[i] && PlayerRef.GetItemCount(applied) > 0
				; Player already escaped the temporary mod-spawned swap toy -> clean up spare copy
				PlayerRef.RemoveItem(applied, 1, True)
			EndIf
		EndIf
		If slotOk && saved != None
			If IsDeviceActuallyWorn(saved, kws[i])
				slotOk = True
			ElseIf PlayerRef.GetItemCount(saved) > 0
				libs.LockDevice(PlayerRef, saved, False)
				Utility.Wait(0.15)
				slotOk = IsDeviceActuallyWorn(saved, kws[i])
			Else
				slotOk = False
			EndIf
		EndIf
		If slotOk
			_wagerAppliedToys[i] = None
			_wagerSavedToys[i] = None
			_wagerWasModSpawned[i] = False
		Else
			allRestored = False
		EndIf
		i += 1
	EndWhile

	RelockPendingOuterLayers()
	If allRestored
		_wagerSwapActive = False
	EndIf
	Return allRestored
EndFunction

; --- Reworked Escape Wager: Keep worn Heavy/Mittens/Chastity, add obstacle only if none worn, Plug-first vibrators [1-4], track removing ALL vibrating toys! ---
; Returns >0 (count M of vibrating targets filled into akOutTargets), -1 (deadlocked worn restraint), -2 (no eligible obstacle/vibrating device), -3 (needs lockpicks)
Int Function PrepareEscapeWager(Armor[] akOutTargets, Int aiExpectedEpoch = -1)
	EnsureArrays()
	DPTController c = Ctrl()
	zadLibs libs = c.Libs
	Int myEpoch = aiExpectedEpoch
	If myEpoch < 0
		myEpoch = c.SessionEpoch
	EndIf
	If libs == None || PlayerRef == None || c.SessionEpoch != myEpoch
		Return -2
	EndIf

	; Step 1: Reject immediately if any currently worn obstacle or vibrating toy is deadlocked or lacks lockpicks (counting DD TheSafe!)
	Int elig = CheckEscapeWagerEligibility()
	If elig != 0
		Return elig
	EndIf

	Int targetMin = c.EscapeMinVibrators
	If targetMin < 1
		targetMin = 1
	ElseIf targetMin > 4
		targetMin = 4
	EndIf

	Bool hasLockpicks = (GetEffectiveLockpickCount() > 0)

	; Plugs FIRST (no lockpicks needed to pull out once hands/belt are free), then Piercings (lockpick-only)!
	Keyword[] toyKws = new Keyword[4]
	toyKws[0] = libs.zad_DeviousPlugVaginal
	toyKws[1] = libs.zad_DeviousPlugAnal
	toyKws[2] = libs.zad_DeviousPiercingsVaginal
	toyKws[3] = libs.zad_DeviousPiercingsNipple

	Armor[] fallbackToys = new Armor[4]
	fallbackToys[0] = libs.plugSoulgemVag
	fallbackToys[1] = libs.plugSoulgemAn
	fallbackToys[2] = libs.piercingVSoul
	fallbackToys[3] = libs.piercingNSoul

	; Count currently worn vibrating toys first
	Int vibCount = 0
	Int i = 0
	While i < 4
		If PlayerRef.WornHasKeyword(toyKws[i])
			Armor wornToy = GetWornDeviceAny(toyKws[i])
			If wornToy != None && IsArmorVibratingToy(wornToy)
				vibCount += 1
			EndIf
		EndIf
		i += 1
	EndWhile

	; Step 2: Top up vibrating toys to at least targetMin (Plugs first; skip lockpick-only Piercings if player truly has 0 lockpicks!)
	If vibCount < targetMin && c.SessionEpoch == myEpoch
		Bool liftedBelt = False
		Bool liftedBra = False
		If IsChannelBlockedByBelt(False) || IsChannelBlockedByBelt(True)
			liftedBelt = LiftBlockingBelt()
		EndIf
		If IsBreastBlockedByBra()
			liftedBra = LiftBlockingBra()
		EndIf

		; Pass A: Add vibrating toys into empty Plug/Piercing slots (respecting preset prefs, falling back to Soul Gem toys)
		i = 0
		While i < 4 && vibCount < targetMin && c.SessionEpoch == myEpoch
			If !PlayerRef.WornHasKeyword(toyKws[i]) && (i < 2 || hasLockpicks)
				Bool blockedSlot = False
				If (i == 0 || i == 2) && IsChannelBlockedByBelt(False)
					blockedSlot = True
				ElseIf i == 1 && IsChannelBlockedByBelt(True)
					blockedSlot = True
				ElseIf i == 3 && IsBreastBlockedByBra()
					blockedSlot = True
				EndIf
				If !blockedSlot
					Armor added = None
					If EquipKeywordDevice(toyKws[i], "soulgem", False, False, False, False, myEpoch)
						added = GetWornDeviceAny(toyKws[i])
						If added != None && (!IsArmorVibratingToy(added) || CheckDeviceEscapableState(added) != 1)
							; Picked non-vibrating or non-escapable item -> remove and use guaranteed vibrating fallback below
							UnlockSpecificAppliedDevice(added)
							added = None
						EndIf
					EndIf
					If added == None && fallbackToys[i] != None && IsCandidateCompliant(fallbackToys[i], False, False, False, False) && CheckDeviceEscapableState(fallbackToys[i]) == 1 && c.SessionEpoch == myEpoch
						Bool spawned = (PlayerRef.GetItemCount(fallbackToys[i]) == 0)
						If libs.LockDevice(PlayerRef, fallbackToys[i], False)
							Utility.Wait(0.15)
						EndIf
						If IsDeviceActuallyWorn(fallbackToys[i], toyKws[i])
							added = fallbackToys[i]
							_wagerSavedToys[i] = None
							_wagerAppliedToys[i] = fallbackToys[i]
							_wagerWasModSpawned[i] = spawned
							_wagerSwapActive = True
						EndIf
					EndIf
					If added != None && IsArmorVibratingToy(added)
						vibCount += 1
					EndIf
				EndIf
			EndIf
			i += 1
		EndWhile

		; Pass B: If still below targetMin, temporarily swap worn NON-vibrating non-quest Plug/Piercing slots (restored on finish/OOC!)
		i = 0
		While i < 4 && vibCount < targetMin && c.SessionEpoch == myEpoch
			Armor fbB = fallbackToys[i]
			Bool fbAllowedB = (fbB != None) && (!DPTNative.IsScannerReady() || !DPTNative.IsDeviceExcluded(fbB)) && (CheckDeviceEscapableState(fbB) == 1)
			If PlayerRef.WornHasKeyword(toyKws[i]) && fbAllowedB && (i < 2 || hasLockpicks)
				Armor cur = GetWornDeviceAny(toyKws[i])
				If cur != None && !IsArmorVibratingToy(cur) && !cur.HasKeyword(libs.zad_QuestItem)
					Keyword curPrim = zadNativeFunctions.GetPropertyForm(cur, "zad_DeviousDevice", None) as Keyword
					If curPrim == toyKws[i]
						Bool blockedSlotB = False
						If (i == 0 || i == 2) && IsChannelBlockedByBelt(False)
							blockedSlotB = True
						ElseIf i == 1 && IsChannelBlockedByBelt(True)
							blockedSlotB = True
						ElseIf i == 3 && IsBreastBlockedByBra()
							blockedSlotB = True
						EndIf
						If !blockedSlotB
							Armor curRend = zadNativeFunctions.GetRenderDevice(cur)
							SafeUnlockDevice(cur, curRend, toyKws[i], False, False)
							Utility.Wait(0.2)
							If !IsDeviceActuallyWorn(cur, toyKws[i])
								; Record original device IMMEDIATELY after unlock so failed replacement or Safeword can ALWAYS restore it!
								_wagerSavedToys[i] = cur
								_wagerAppliedToys[i] = None
								_wagerWasModSpawned[i] = False
								_wagerSwapActive = True
								Bool lockOkB = False
								Bool spawnedB = (PlayerRef.GetItemCount(fbB) == 0)
								If IsCandidateCompliant(fbB, False, False, False, False) && c.SessionEpoch == myEpoch
									If libs.LockDevice(PlayerRef, fbB, False)
										Utility.Wait(0.15)
									EndIf
									lockOkB = IsDeviceActuallyWorn(fbB, toyKws[i])
								EndIf
								If lockOkB
									_wagerAppliedToys[i] = fbB
									_wagerWasModSpawned[i] = spawnedB
									vibCount += 1
								Else
									; Replacement failed -> restore original and ONLY clear saved backup if verified worn again!
									Bool curRestored = False
									If PlayerRef.GetItemCount(cur) > 0
										libs.LockDevice(PlayerRef, cur, False)
										Utility.Wait(0.15)
										curRestored = IsDeviceActuallyWorn(cur, toyKws[i])
									EndIf
									If curRestored
										_wagerSavedToys[i] = None
									EndIf
								EndIf
							EndIf
						EndIf
					EndIf
				EndIf
			EndIf
			i += 1
		EndWhile

		If liftedBelt || liftedBra
			RelockPendingOuterLayers()
		EndIf
	EndIf

	If c.SessionEpoch != myEpoch
		RestoreEscapeWagerSwaps()
		Return -2
	EndIf

	; Collect ALL currently worn vibrating toys as the challenge removal targets (0 / M)
	Int targetCount = 0
	i = 0
	While i < 4
		akOutTargets[i] = None
		If PlayerRef.WornHasKeyword(toyKws[i])
			Armor wt = GetWornDeviceAny(toyKws[i])
			If wt != None && IsArmorVibratingToy(wt)
				Int escSt = CheckDeviceEscapableState(wt)
				If escSt != 1
					RestoreEscapeWagerSwaps()
					Return escSt
				EndIf
				akOutTargets[targetCount] = wt
				targetCount += 1
			EndIf
		EndIf
		i += 1
	EndWhile

	If targetCount < 1
		RestoreEscapeWagerSwaps()
		Return -2
	EndIf

	; Step 3: Ensure at least ONE obstacle (Heavy Bondage / Mittens / blocking Chastity) is worn!
	; Keep existing worn restraints untouched; ONLY add an escapable obstacle if none of the 3 is worn!
	Bool hasObstacle = PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage) || PlayerRef.WornHasKeyword(libs.zad_DeviousBondageMittens) || HasBlockingChastityForWagerTargets(akOutTargets, targetCount)
	If !hasObstacle && c.SessionEpoch == myEpoch
		Bool allowHeavy = c.AllowHeavyBondage && (c.SessionMode != 1 || c.TravelAllowHeavy)
		Bool allowChastity = (c.Strategy != 1)
		Bool addedObs = False

		If c.Strategy == 2 && allowChastity
			If !PlayerRef.WornHasKeyword(libs.zad_DeviousBelt) && EquipKeywordDevice(libs.zad_DeviousBelt, "full", True, True, False, False, myEpoch)
				addedObs = HasBlockingChastityForWagerTargets(akOutTargets, targetCount)
			EndIf
			If !addedObs && !PlayerRef.WornHasKeyword(libs.zad_DeviousBra) && EquipKeywordDevice(libs.zad_DeviousBra, "", True, True, False, False, myEpoch)
				addedObs = HasBlockingChastityForWagerTargets(akOutTargets, targetCount)
			EndIf
		EndIf

		If !addedObs && allowHeavy && c.SessionEpoch == myEpoch
			If Utility.RandomInt(0, 1) == 0
				If !PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage)
					addedObs = EquipKeywordDevice(libs.zad_DeviousHeavyBondage, "", True, False, True, False, myEpoch)
				EndIf
				If !addedObs && !PlayerRef.WornHasKeyword(libs.zad_DeviousBondageMittens)
					addedObs = EquipKeywordDevice(libs.zad_DeviousBondageMittens, "", True, False, True, False, myEpoch)
				EndIf
			Else
				If !PlayerRef.WornHasKeyword(libs.zad_DeviousBondageMittens)
					addedObs = EquipKeywordDevice(libs.zad_DeviousBondageMittens, "", True, False, True, False, myEpoch)
				EndIf
				If !addedObs && !PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage)
					addedObs = EquipKeywordDevice(libs.zad_DeviousHeavyBondage, "", True, False, True, False, myEpoch)
				EndIf
			EndIf
		EndIf

		If !addedObs && allowChastity && c.SessionEpoch == myEpoch
			If !PlayerRef.WornHasKeyword(libs.zad_DeviousBelt) && EquipKeywordDevice(libs.zad_DeviousBelt, "full", True, True, False, False, myEpoch)
				addedObs = HasBlockingChastityForWagerTargets(akOutTargets, targetCount)
			EndIf
			If !addedObs && !PlayerRef.WornHasKeyword(libs.zad_DeviousBra) && EquipKeywordDevice(libs.zad_DeviousBra, "", True, True, False, False, myEpoch)
				addedObs = HasBlockingChastityForWagerTargets(akOutTargets, targetCount)
			EndIf
		EndIf

		hasObstacle = PlayerRef.WornHasKeyword(libs.zad_DeviousHeavyBondage) || PlayerRef.WornHasKeyword(libs.zad_DeviousBondageMittens) || HasBlockingChastityForWagerTargets(akOutTargets, targetCount)
	EndIf

	If !hasObstacle || c.SessionEpoch != myEpoch
		RestoreEscapeWagerSwaps()
		Return -2
	EndIf
	Return targetCount
EndFunction
