# Q&A — quest1 (host1)

The questions asked of the user on host1 with the answers, the answers agents gave
with tomAi_answerUser and the process decisions, one block each, appended in time order.
The Q&A editor (`@T: Questions and Answers`) shows every host's journal of the quest together.


<!-- qa {"id":"qmb1x2y3-a1b2c","kind":"question","time":"2026-12-01T09:05:00.000Z","host":"host1","session":"default@default","run":"default","tool":"tomAi_askUser","title":"Which format?","choices":["YAML","JSON"]} -->
### 2026-12-01T09:05:00.000Z · Question: Which format?

- **Tool:** `tomAi_askUser` · **Session:** default@default · **Run:** default
- **Choices:** YAML / JSON

#### Question 1

> Which format should the export use?
>
> The importer reads both.

<!-- qa {"id":"amb1x2z9-a1b2d","kind":"answer","time":"2026-12-01T09:07:30.000Z","host":"host1","session":"default@default","run":"default","tool":"tomAi_askUser","title":"Which format?","questionId":"qmb1x2y3-a1b2c","source":"vscode"} -->
### 2026-12-01T09:07:30.000Z · Answer: Which format?

- **Tool:** `tomAi_askUser` · **Session:** default@default · **Run:** default · **Answers:** qmb1x2y3-a1b2c · **Via:** vscode

#### Answer

> YAML

<!-- qa {"id":"qmb1x3a0-a1b2e","kind":"answerGiven","time":"2026-12-01T09:10:00.000Z","host":"host1","title":"Where the export goes","answerId":"ans-001","suggestedPrompts":["Open the export"]} -->
### 2026-12-01T09:10:00.000Z · Answer given: Where the export goes

- **Suggested prompts:** Open the export

#### User's question

> Where does the export go?

#### Answer

> Into `out/export.yaml`.

<!-- qa {"id":"dmb1x4b1-a1b2f","kind":"decision","time":"2026-12-01T09:12:00.000Z","host":"host1","run":"run1","title":"Jump to step review"} -->
### 2026-12-01T09:12:00.000Z · Process decision: Jump to step review

#### Details

> - **From:** implement
> - **To:** review

<!-- qa {"id":"a-append1","kind":"answer","time":"2027-01-01T09:31:00.000Z","host":"host1","session":"default@default","tool":"tomAi_askUser","title":"Which way?","questionId":"q-append1","source":"vscode"} -->
### 2027-01-01T09:31:00.000Z · Answer: Which way?

- **Tool:** `tomAi_askUser` · **Session:** default@default · **Answers:** q-append1 · **Via:** vscode

#### Answer

> The second.
>
> Because it is shorter.


