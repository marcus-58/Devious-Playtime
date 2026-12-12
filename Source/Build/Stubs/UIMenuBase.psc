Scriptname UIMenuBase extends Quest

Int Function OpenMenu(Form akForm = None, Form akReceiver = None)
	Return 0
EndFunction

Function ResetMenu()
EndFunction

Int Function GetResultInt()
	Return -1
EndFunction

Float Function GetResultFloat()
	Return -1.0
EndFunction

String Function GetResultString()
	Return ""
EndFunction

Form Function GetResultForm()
	Return None
EndFunction

Function SetPropertyInt(String asPropertyName, Int aiValue)
EndFunction

Function SetPropertyFloat(String asPropertyName, Float afValue)
EndFunction

Function SetPropertyBool(String asPropertyName, Bool abValue)
EndFunction

Function SetPropertyString(String asPropertyName, String asValue)
EndFunction

Function SetPropertyForm(String asPropertyName, Form akValue)
EndFunction

Function SetPropertyStringA(String asPropertyName, String[] asValue)
EndFunction

Function SetPropertyIndexInt(String asPropertyName, Int aiIndex, Int aiValue)
EndFunction

Function SetPropertyIndexBool(String asPropertyName, Int aiIndex, Bool abValue)
EndFunction

Function SetPropertyIndexString(String asPropertyName, Int aiIndex, String asValue)
EndFunction

Int Function GetPropertyInt(String asPropertyName)
	Return -1
EndFunction
