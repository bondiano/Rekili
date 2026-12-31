<!--
Purpose: Every field of the Priorities editor, and which do nothing on Forever.
Type: Reference
Audience: theorycrafters
Prerequisites: [APL overview](APL-Overview).
-->
Open **Esc → Settings → AddOns → Rekili → Open Rotation Editor** to edit the active priority. The left side of the window lists your priorities by specialization. You can also reach the editor from `/rekili` under **Priorities → your specialization → the priority**.

A built-in priority receives updates with the addon. Select **Edit a copy** to keep your changes in a separate priority, or **Start from scratch** for an empty priority in the same specialization. Both open in the editor immediately. Select Activate when you want the engine to use the new priority. For a worked example, see [Your first custom priority](APL-Tutorial-Your-First-Custom-Priority).

Use **Preview active** or `/rek preview` outside combat to compare the first three recommendations for one, two and three enemies over six and 90 seconds. The preview always uses the active priority, even while you edit another copy. It keeps your current resources, auras and cooldowns. Hover over the first highlighted difference to see the rules behind both choices. Use “Refresh” to recalculate after changes.

## The tabs

| Tab | What it holds |
|---|---|
| **Rotation Editor** | The ordered rules, their conditions, and controls for copying, building and activating a priority |
| **Summary** | Whether the priority is active, its name and specialization, its description, and buttons to copy it and to reload a built-in priority or delete a custom one |
| **Source** | The author, the date, the source link, and the SimulationCraft text with its **Import** button and **Import Log** |
| **Action Lists** | One list and one entry at a time, with the fields of the selected entry |
| **Export** | The **Priority Export String**, to share the priority |

The buttons beside **Priority Name** on the **Summary** tab are icons. Hover over one for its name: Copy Priority, Reload Priority (built-in priorities only) or Delete Priority (custom priorities only).

The **Priorities** page itself has **Create a New Priority**, with **Priority Name**, **Specialization** and **Create New Pack**, and **Import / Export** for share strings.

## Editing rules in the Rotation Editor

Choose an **Action List** or use **Search rules** to find entries across lists. Click a row to expand it. In a copy, choose the comparison and value for a stack count or edit a compound rule in **APL expression**. Click **Apply condition** to save. **Restore original condition** brings back the previous expression.

An empty list starts with **Add base ability**. Choose the spell that should be used when earlier rules do not match. Select its row and use **Insert above** to give a conditional ability higher priority. **Move up** and **Move down** change the order without retyping the rule. **Add rule at end** appends a lower-priority rule.

**Check condition** is collapsed when you open a rule. Expand it to evaluate the saved condition on your character. For a numeric comparison, enter an **Example value** to see which rule would match first if the spells were ready. The example stops when it reaches a rule that needs more information. For a full recommendation trace in combat, use a [snapshot](Reading-A-Snapshot).

## Detailed fields

The table below lists the detailed option fields, shown for the Warrior's Arms priority: list names such as `cd_racials`, the action counts and the **Specialization** choices are that priority's. The Shown column is taken with the first line of the Arms `default` list selected, a `call_action_list` line, so the second **Action List** field (the list that line names) reads Yes; it shows only on a `call_action_list` or `run_action_list` line. The **Action Lists** fields shown depend on the entry's action, and the Shown column marks those that appear only in some cases: for example **Variable Name** appears only on a `variable` line. **Stress Test Results** has no description: it shows the automatic stress test's result and the warnings about this priority, made when the export string is built. The field that pools for the next entry is shown as "Pool for Next Entry" followed by the next line's ability.

<!-- GENERATED:options-editor -->
<!-- /GENERATED -->

Each **Action Lists** field stores one line option. [APL line options](APL-Line-Options) gives the option behind each field.

### Editing an entry in Action Lists

Under **Rule options**, choose **Advanced entry options** to open the selected rule in **Action Lists**, where you can edit its action parameters, display options and modifiers.

![The Action Lists tab of a copied Feral priority with entry 6, Ferocious Bite, selected and its condition in the Conditions box](images/APL-Priority-Editor-1.png)
<!-- Rekili 0.11.0; Druid Feral; options, Priorities, Feral copy, Action Lists tab -->

- Choose the list in **Action List** and the line in **Entry**. A new list is added with **Add List** and a new line with **Create New Entry**.
- A change to a field takes effect at once, without an import. The **Conditions** box keeps the text exactly as typed, so the importer's conversions do not apply there ([Line edge cases](APL-Syntax-Reference#line-edge-cases)).
- **Enabled** switches one line off without deleting it.
- An entry's fields come in this order: the action and its parameters, a **Condition** section (**Description**, then the variable fields on a `variable` line, the pooling fields on a `pool_resource` line, **Conditions**, and the variable's **Value** fields), then a **Display** section (**Caption**, **Label**, **Label Condition**, **Icon**, **Icon Condition**), then the modifiers.

### Importing text

**Import** on the **Source** tab updates the priority's lists from the text in **Priority (SimulationCraft Action Priority List)**. It is available only while the character is in the priority's specialization. Every change the importer made, and every line it could not use, is listed in **Import Log**.

When you import again, an unchanged entry in the same list keeps its selection and its saved condition for **Restore original condition**, even if its position changes. Identical entries match in order, once each. A changed or removed entry loses its saved edit. Importing identical lists leaves the date alone. Text without actions leaves the priority intact.

If a condition fails at runtime, Rekili skips that line, records the error once per operation and tries it again on the next evaluation. Other lines can still supply a recommendation.

## Fields that do nothing on Forever

These fields are shown and saved, but nothing in Rekili reads them:

| Field | Shown for | Note |
|---|---|---|
| **Max Energy** | A Ferocious Bite line | Part of a pooling option that nothing reads |
| **Pooling Time** | A `pool_resource` line without pooling for the next entry | Pooling for a fixed time is not implemented. |
| **Use While Casting** | Every ability line | |
| **Test Conditions Immediately**, **Additional Immediate Criteria** | Every line | They act only on `call_action_list`, `run_action_list` and `use_items` lines. |

> [!WARNING]
> **Different from retail Hekili:** Pooling options carried over from the original Hekili are not needed. Each line already waits for its own cost in the forecast.

## See also

- [APL line options](APL-Line-Options)
- [APL tutorial: your first custom priority](APL-Tutorial-Your-First-Custom-Priority)
- [Profiles and sharing](Profiles-And-Sharing)
