<!--
Purpose: The index of every public function, event and name another addon or a WeakAura can use, with its source and its page.
Type: Reference
Audience: addon and WeakAura authors
Prerequisites: [Integration overview](Integration-Overview).
-->
The **integration reference** lists every function, event and name of Rekili's integration surface, with the file it is in and the page that describes it: its arguments, what it returns, when it runs and an example. The [Integration overview](Integration-Overview) explains what the surface promises and how to detect Rekili. Nothing on this page is generated.

| Name | Kind | Source | Described in |
|---|---|---|---|
| `Rekili:RegisterRecommendationListener` | Function | `src/Rekili/Integrations/Recommendations.lua` | [Recommendation listeners](Integration-Recommendation-Listeners#registerrecommendationlistener) |
| `Rekili:UnregisterRecommendationListener` | Function | `src/Rekili/Integrations/Recommendations.lua` | [Recommendation listeners](Integration-Recommendation-Listeners#unregisterrecommendationlistener) |
| The recommendation record | Table fields | `src/Rekili/Engine/Output.lua` | [Recommendation listeners](Integration-Recommendation-Listeners#the-recommendation-record) |
| The payload | Table | `src/Rekili/Integrations/Recommendations.lua` | [Recommendation listeners](Integration-Recommendation-Listeners#payload) |
| `REKILI_RECOMMENDATION_UPDATE` | WeakAuras event | `src/Rekili/Integrations/Recommendations.lua` | [WeakAuras](Integration-WeakAuras#rekili_recommendation_update) |
| `Rekili:RegisterButtonProvider` | Function | `src/Rekili/Integrations/Buttons.lua` | [Button providers](Integration-Button-Providers#registerbuttonprovider) |
| `Rekili:UnregisterButtonProvider` | Function | `src/Rekili/Integrations/Buttons.lua` | [Button providers](Integration-Button-Providers#reference) |
| `Rekili:ButtonsChanged` | Function | `src/Rekili/Integrations/Buttons.lua` | [Button providers](Integration-Button-Providers#buttonschanged) |
| `Rekili.ButtonProviderAPI` | Number | `src/Rekili/Integrations/Buttons.lua` | [Button providers](Integration-Button-Providers#reference) |
| `Rekili:RegisterDisplayStyle` | Function | `src/Rekili/UI/Styles.lua` | [Display styles](Integration-Display-Styles#registerdisplaystyle) |
| `Rekili.DisplayStyleAPI` | Number | `src/Rekili/UI/Styles.lua` | [Display styles](Integration-Display-Styles#reference) |
| `Rekili:GetToggleState` | Function | `src/Rekili/Options/Options.lua` | [Toggles and commands](Integration-Toggles-And-Commands#gettogglestate) |
| `REKILI_TOGGLE` | WeakAuras event | `src/Rekili/Options/Options.lua` | [Toggles and commands](Integration-Toggles-And-Commands#rekili_toggle) |
| The public chat commands | Commands | `src/Rekili/Options/ChatCommands.lua` | [Toggles and commands](Integration-Toggles-And-Commands#chat-commands-in-macros) |
| `Rekili` (LibDataBroker) | Data source name | `src/Rekili/UI/UI.lua` | [Toggles and commands](Integration-Toggles-And-Commands#the-libdatabroker-data-source) |
| `Rekili:RegisterSnapshotListener` | Function | `src/Rekili/Engine/Snapshot.lua` | [Snapshot listeners](Integration-Snapshot-Listeners#registersnapshotlistener) |
| `Rekili:UnregisterSnapshotListener` | Function | `src/Rekili/Engine/Snapshot.lua` | [Snapshot listeners](Integration-Snapshot-Listeners#unregistersnapshotlistener) |
| `Rekili.IsForever` | Function | `src/Rekili/Rekili.lua` | [Integration overview](Integration-Overview#detecting-rekili) |
| `Rekili.Version` | String | `src/Rekili/Rekili.lua` | [Integration overview](Integration-Overview#detecting-rekili) |
