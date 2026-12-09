# SU-IFMS Phase 5 Procurement & Finance Decision Request

## Purpose

SU-IFMS already has a supplier and draft Purchase Order register, an IQD/USD currency and exchange-rate source foundation, and generic organizational identity/type/version tables. The organization tables are empty and inaccessible to application clients; there are no memberships or Purchase Requisitions yet.

The next workflow must follow Soran University rules rather than software assumptions. This questionnaire asks for institutional decisions and authoritative references, not database or application design choices. Responses may be recorded as “not decided” with an owner and target date; please do not infer a rule solely to complete the form.

The repository's official-source evidence review records supplied research notes reportedly derived from University FC Portal files, pending independent source verification. Those notes provide context only. They do not establish approved membership, procurement, budget, audit, or access policy. Public organizational information must not be used to infer SU-IFMS permissions or authority.

## 1. Organizational ownership and membership

### ORG-01 — Authoritative organizational source

- **Question:** Which University office or approved system is the authoritative source for organizational units and staff-to-unit assignments? Who certifies an initial or changed dataset for SU-IFMS, and what controlled document/export is the source of record?
- **Why needed:** Unit ownership and membership must be based on confirmed institutional data, not public charts, profile fields, or user-entered labels.
- **Suggested answer format:** Provide system/office name, accountable custodian, and policy/order/data-source reference; identify who certifies each load/change.
- **Requested confirming functions:** Administration, Human Resources, IT/system administration, with Finance and Procurement/General Contracts reviewing financial scope; accountable authority to be confirmed by the University.
- **Blocks:** Loading real organizational records and membership; unit-owned PR and unit-scoped access.
- **Decision/evidence reference:** ORG-01, ORG-03, ORG-04; Phase 5B.1 identity foundation; official-source evidence review (provenance limited).

### ORG-09 — Staff-to-unit assignment source and stewardship

- **Question:** What record or approved process establishes a staff member's assignment to a unit for SU-IFMS, and which function may create, change, end, or correct that assignment?
- **Why needed:** RBAC roles, profile data, job titles, email, and administrative positions do not prove organizational membership or authorization.
- **Suggested answer format:** Name the authoritative record/process and steward; list allowed assignment changes and required approval/evidence. Attach or cite the applicable instruction.
- **Requested confirming functions:** Human Resources, Administration, IT/system administration, and Internal Audit for control evidence; final authority to be identified.
- **Blocks:** Membership records and membership-based PR authorization.
- **Decision/evidence reference:** ORG-09, ORG-14, AUD-03; Phase 5B.2 recommendation to defer membership pending source and semantics.

### ORG-12 — Effective event/date for membership

- **Question:** Which institutional event makes a staff-to-unit assignment effective or ends it? What date/time on the approved record controls that change, including transfer, reassignment, leave/return, or termination of assignment?
- **Why needed:** SU-IFMS must distinguish when an assignment applies from when it was entered; an ambiguous date could grant access too early or retain it too long.
- **Suggested answer format:** Provide event-to-effective-date rules and the controlling field/document. State date-only or timestamp, applicable time zone/boundary rule, and whether future or retroactive changes are allowed. If rules differ by event, list each.
- **Requested confirming functions:** Human Resources and Administration, IT/system administration, with Internal Audit reviewing access implications; authority to confirm must be stated.
- **Blocks:** Determining active membership for PR creation, visibility, and historical access.
- **Decision/evidence reference:** ORG-05, ORG-12; reported 2024 structure date in the evidence review does not define membership dates.

### ORG-10 — Multiple simultaneous memberships

- **Question:** May a staff member belong to more than one organizational unit at the same time? If yes, are there limits or distinct assignment kinds relevant to financial work?
- **Why needed:** The system must not assume one unit per person or infer a financial owner from a default unit.
- **Suggested answer format:** Yes/No; if yes, describe allowed cases and provide the governing reference. State “not decided” if no rule is approved.
- **Requested confirming functions:** Human Resources and Administration, with Procurement and Finance identifying relevant operating cases.
- **Blocks:** Unit selection and authorization for staff who may act for multiple units.
- **Decision/evidence reference:** ORG-10, PR-03.

### ORG-18 — Owning unit and requester relationship

- **Question:** Which organizational unit owns a PR for institutional reporting and accountability? Can the owning unit differ from the requester’s unit or from the unit that funds the purchase? How must the applicable organizational context be preserved when the structure later changes?
- **Why needed:** Requester identity, owning unit, membership, budget/funding ownership, and procurement authority are separate facts. Historical financial attribution must survive organizational changes.
- **Suggested answer format:** Describe owner-selection rule and permitted owner/requester/funder combinations; identify required historical evidence and cite the policy/reference.
- **Requested confirming functions:** Finance/Budget, Administration, Procurement/General Contracts, and relevant requesting units; confirming authority to be identified.
- **Blocks:** PR ownership, unit access, budget ownership, and historical reporting design.
- **Decision/evidence reference:** ORG-18, BUD-01, BUD-08; approved architectural invariant “Organizational change is data, not schema.”

### PR-02 and PR-03 — Membership requirement and on-behalf creation

- **Question:** Must a PR creator be an active member of its owning unit at creation/submission? May a person create a PR for a unit they do not belong to, and if so, who authorizes that action and for what scope/period?
- **Why needed:** Membership does not automatically grant permission; on-behalf authority cannot be inferred from manager title, role, hierarchy, or profile.
- **Suggested answer format:** Select one: active membership required / membership not required / varies by case. Separately answer on-behalf: prohibited / permitted under named approval/delegation / other. Cite the rule and identify how authorization is evidenced.
- **Requested confirming functions:** Human Resources, Administration, Procurement/General Contracts, Finance, Legal Affairs/Contracts, and IT security; University authority to confirm the rule.
- **Blocks:** PR creator eligibility, unit assignment, and secure creation authorization.
- **Decision/evidence reference:** PR-02, PR-03, ORG-15; Phase 5B.2 authorization criteria.

## 2. Purchase Requisition definition

### PR-01 — Who may create a PR

- **Question:** Which staff population may prepare a draft PR, and which capability or institutional authorization is required to do so?
- **Why needed:** Existing `procurement.create` supports the supplier/PO register and does not establish who may request purchases.
- **Suggested answer format:** Describe eligible population and any conditions; cite an approved rule. Distinguish preparation from submission, review, and approval.
- **Requested confirming functions:** Procurement/General Contracts, Administration/Human Resources, IT security, and requesting-unit representatives; authority to be identified.
- **Blocks:** A defensible PR creation permission and eligibility rule.
- **Decision/evidence reference:** PR-01; existing procurement capability scope; PR foundation plan.

### PR-08 — Minimum PR header

- **Question:** What business information must a requester provide in a draft PR in addition to the requester and owning unit? Which fields become mandatory only at submission?
- **Why needed:** Required fields determine the record contract; adding guessed fields can conflate a request with sourcing, a budget allocation, or a PO.
- **Suggested answer format:** Provide a field list and mark each “draft required,” “submission required,” “optional,” or “not applicable.” Identify required attachment/document types and reference policy if any.
- **Requested confirming functions:** Procurement/General Contracts, Finance/Budget, requesting-unit representatives, and Records/IT; confirming authority to be identified.
- **Blocks:** PR header and submission validation.
- **Decision/evidence reference:** PR-08, PR-16; consolidated specification distinguishes PR from supplier PO.

### PR-09 — Minimum line data and line-count gate

- **Question:** What information must each line contain at draft save and at submission (for example description/specification, quantity, unit, category, or supporting evidence)? Must a draft have a line before it can be saved, or is at least one line required only before submission?
- **Why needed:** Every submitted PR eventually requires at least one line, but the minimum draft line contract is not defined.
- **Suggested answer format:** Provide a field list with required stage for each field; select “line required to save draft” or “line required only to submit.” Identify any category/evidence rules and cite their authority.
- **Requested confirming functions:** Procurement/General Contracts, requesting units, and Finance for any monetary fields; stores/receiving for downstream unit/evidence needs.
- **Blocks:** PR line schema, draft creation, and submission validation.
- **Decision/evidence reference:** PR-09, PR-16; approved direction that submitted PRs require at least one line.

### PR-10 — Quantity precision

- **Question:** May requested quantities be fractional? What range and decimal precision are required for goods and services?
- **Why needed:** Quantity capacity affects valid requests and later fulfillment; it must not be inferred from existing accounting or budget amount scales.
- **Suggested answer format:** Yes/No for fractions; provide maximum range and decimal places, with examples or category-specific rules if needed.
- **Requested confirming functions:** Procurement/General Contracts, requesting units, and stores/receiving; Finance where quantities affect valuation.
- **Blocks:** Quantity-bearing PR lines.
- **Decision/evidence reference:** PR-10.

### PR-11 — Unit-of-measure governance

- **Question:** Should units of measure be entered as descriptive text or chosen from an approved list? Who approves additions, translations, and any “other” value?
- **Why needed:** Consistent units help compare sourcing responses and record receipt, but no University vocabulary is established in the repository.
- **Suggested answer format:** Select free text / controlled list / list plus approved “other”; name steward and provide current approved list or policy reference if applicable.
- **Requested confirming functions:** Procurement/General Contracts and stores/receiving, with requesting units and IT/system administration.
- **Blocks:** Production line validation and standardized receiving data.
- **Decision/evidence reference:** PR-11.

### PR-12 and PR-13 — Draft estimates and price precision

- **Question:** May a draft PR include estimated unit prices? If yes, what source/evidence and non-binding label are required, and what IQD/USD input precision should be accepted before any formal budget or commitment stage?
- **Why needed:** A draft estimate must not be mistaken for a quotation, approved price, budget commitment, or authoritative total. Repository `numeric(20,2)` budget values do not settle PR price precision.
- **Suggested answer format:** Select no estimates / optional non-binding estimate / estimates only at a later stage. If allowed, provide source/evidence requirements and decimal precision by currency; state whether any draft total may be displayed or used.
- **Requested confirming functions:** Finance/Accounting and Procurement/General Contracts; authority to approve monetary conventions to be identified.
- **Blocks:** Priced lines, draft totals, and price-based budget screening.
- **Decision/evidence reference:** PR-12, PR-13, PR-14, FX-06; fractional workbook estimates in the evidence review are context, not a precision rule.

## 3. Draft access and lifecycle

### PR-04, PR-05, and PR-06 — Draft audience

- **Question:** Who may view a draft PR: its creator only, other members of the exact owning unit, named unit staff, or Procurement/Contracts? May Procurement/Contracts view it before submission, and for what purpose?
- **Why needed:** Draft visibility determines confidential planning access. Neither `procurement.view` nor organizational hierarchy should imply PR visibility.
- **Suggested answer format:** For each audience (creator, same-unit colleagues, Procurement/Contracts, other reviewers), answer allow/deny and conditions. State whether access is read-only and cite policy.
- **Requested confirming functions:** Procurement/General Contracts, Administration/Human Resources, IT security, Finance, and requesting units; authority to be confirmed.
- **Blocks:** PR header and line read policies and draft collaboration.
- **Decision/evidence reference:** PR-04, PR-05, PR-06; approved separation of capability, membership, and hierarchy.

### PR-15 — Draft editing and deletion

- **Question:** Who may edit a draft, which fields/lines may change, and may a draft be deleted or only withdrawn/cancelled? What history must remain after a correction?
- **Why needed:** Create-only immutable records may not support normal drafting; editable records without an approved history rule can silently lose evidence.
- **Suggested answer format:** Select owner edits / authorized unit edits / controlled return for correction / other; select delete / withdraw / cancel. List retained before/after evidence and required reasons.
- **Requested confirming functions:** Procurement/General Contracts, requesting units, Internal Audit, and Legal/Records; confirming authority to be identified.
- **Blocks:** Usable draft editing/deletion and audit design.
- **Decision/evidence reference:** PR-15, AUD-02, AUD-01.

### PR-16 — Meaning of submission

- **Question:** What makes a PR formally submitted, who may submit it, what completeness/attestation checks apply, and which function receives it next?
- **Why needed:** Submission is a workflow event that may initiate budget review or sourcing; a button or status label cannot define its institutional effect.
- **Suggested answer format:** Provide the submitter eligibility, required attestations/fields, acknowledgment/reference rule, and ordered receiving/review function(s). Cite the governing instruction.
- **Requested confirming functions:** Procurement/General Contracts, Finance/Budget, Administration, and requesting units; authority and sequence to be confirmed.
- **Blocks:** Submission transition and routing.
- **Decision/evidence reference:** PR-16; target lifecycle in the consolidated specification.

### PR-17 — Submitted content and controlled correction

- **Question:** After submission, may the PR or its lines be changed? If correction is allowed, who may request/approve it, and how is the reviewed version preserved?
- **Why needed:** Budget and sourcing reviews must refer to the content actually submitted; silent mutation undermines approvals and historical attribution.
- **Suggested answer format:** Select immutable with amendment/resubmission / return to draft with version history / controlled field changes / other. State actors, sequence, and retained versions.
- **Requested confirming functions:** Procurement/General Contracts, Finance, Internal Audit, and Legal/Records; authority to be identified.
- **Blocks:** Submitted PR review and amendment workflow.
- **Decision/evidence reference:** PR-17, PR-18, AUD-02.

### PR-18 — Cancellation and correction by stage

- **Question:** Who may withdraw, cancel, or correct a PR at draft, submitted, sourcing, award, or PO-linked stages? What reason, approval, and downstream budget/sourcing action is required at each stage?
- **Why needed:** A single cancel action can have different effects once review, sourcing, or a financial reservation has begun; history and any unused funds must remain traceable.
- **Suggested answer format:** Provide a stage-by-stage table of permitted action, authorized function, required reason/evidence, approval, and related release/correction action. Cite the governing rule.
- **Requested confirming functions:** Procurement/General Contracts, Finance/Budget, requesting units, Internal Audit, and Legal/Records; confirming authority to be identified.
- **Blocks:** Submitted PR correction/cancellation and safe downstream release behavior.
- **Decision/evidence reference:** PR-18, BUD-05, AUD-02.

## 4. Procurement, sourcing, and contracting

### PR-16 / PROC-03 — Receipt of submitted PR and sourcing start

- **Question:** Which function receives a submitted PR, what initial review occurs, and what event starts sourcing or determines that no sourcing action is needed?
- **Why needed:** The target lifecycle separates unit request, budget review, procurement/sourcing review, and approval; their handoff is not defined.
- **Suggested answer format:** Provide an ordered sequence of responsible functions and the event/criteria for each handoff. Identify rejected/returned paths and cite the applicable instruction.
- **Requested confirming functions:** Procurement/General Contracts, Finance/Budget, requesting units, and relevant University leadership; actual authority to be confirmed.
- **Blocks:** Submitted PR routing and sourcing intake.
- **Decision/evidence reference:** PR-16, PROC-03; official-source notes do not establish who owns each step.

### PROC-01 — Approval thresholds

- **Question:** What approval thresholds apply to PRs, awards, contracts, and POs, and do they vary by value, currency, category, fund, or procurement method? Which authority approves and changes them?
- **Why needed:** Approval routing cannot use guessed ceilings, and foreign-currency thresholds depend on the institutionally approved amount basis.
- **Suggested answer format:** Provide a signed/current threshold matrix with transaction stage, value basis, currency treatment, effective date, approving authority, and policy/legal reference. If no approved matrix exists, state that threshold-based workflow must remain disabled.
- **Requested confirming functions:** Authorized University leadership/governing authority, Finance, Procurement/General Contracts, and Legal Affairs/Contracts.
- **Blocks:** Threshold-based approval routing and related authorization.
- **Decision/evidence reference:** PROC-01, PROC-02, FX-07.

### PROC-03 — Procurement method and thresholds

- **Question:** Which procurement method applies by transaction value/type, category, funding source, or exception, and what quotation/RFQ/tender thresholds and minimum competition requirements apply?
- **Why needed:** Method selection and tender thresholds are legal/institutional rules and cannot be inferred or invented by SU-IFMS.
- **Suggested answer format:** Attach or cite current laws, regulations, University policies, and instructions. Provide a method/threshold table with effective dates and approving authority; identify any interim manual process.
- **Requested confirming functions:** Procurement/General Contracts and Legal Affairs/Contracts, with Finance and the authorized governing authority.
- **Blocks:** Automated sourcing-method selection and tender workflow.
- **Decision/evidence reference:** PROC-03, PROC-01; no thresholds are set by this request.

### PROC-04 — Sourcing evidence

- **Question:** What documents and records must support each sourcing method, evaluation, exception, and recommendation (for example quotations, tender documents, evaluation rationale, conflict declarations, and approvals)?
- **Why needed:** The record must preserve evidence supporting how a supplier was selected and allow review.
- **Suggested answer format:** Provide an approved method-specific checklist and identify mandatory documents, responsible recorder, and retention/reference policy.
- **Requested confirming functions:** Procurement/General Contracts, Legal Affairs/Contracts, and Internal Audit; authority to be confirmed.
- **Blocks:** Sourcing and award record requirements.
- **Decision/evidence reference:** PROC-04, AUD-02.

### PROC-06 — Supplier evaluation and selection authority

- **Question:** Which function/body evaluates, recommends, approves, and records supplier selection? Are there conflict-of-interest, appeal, or threshold-specific committee requirements?
- **Why needed:** Access to the supplier register or a procurement capability does not establish award authority.
- **Suggested answer format:** Provide approval sequence and responsible function/body by applicable procurement method; attach governing reference and conflict controls.
- **Requested confirming functions:** Procurement/General Contracts, Legal Affairs/Contracts, and authorized University leadership; Internal Audit may advise control evidence.
- **Blocks:** Supplier award and PR-to-PO conversion.
- **Decision/evidence reference:** PROC-06, PROC-02.

### PROC-02 — Contract and PO approval responsibility

- **Question:** Who prepares, reviews, approves, and issues a contract or supplier PO after sourcing, and what delegation/approval sequence applies? Confirm how the rule relates to a PR approval and supplier award.
- **Why needed:** PR, award, contract, and issued PO are distinct stages; the approver and commitment gate cannot be inferred from a status list.
- **Suggested answer format:** Provide stage-by-stage approval sequence, authorized functions/positions by reference, any value bands, and delegation limits/effective dates. Cite the controlling policy/order.
- **Requested confirming functions:** Procurement/General Contracts, Finance, Legal Affairs/Contracts, and authorized leadership.
- **Blocks:** Contract/PO approval and commitment workflow.
- **Decision/evidence reference:** PROC-02, PROC-01, BUD-04.

### PROC-05 — Emergency/direct purchase

- **Question:** Under what circumstances may emergency or direct purchase be used, who authorizes it, what evidence is required, and what retrospective review follows?
- **Why needed:** An ungoverned exception could bypass ordinary competition and approval controls.
- **Suggested answer format:** Provide official policy/legal reference, qualifying conditions, approval sequence, mandatory justification/evidence, and review timing. If no approved route exists, state that no system exception should be enabled.
- **Requested confirming functions:** Procurement/General Contracts, Legal Affairs/Contracts, Finance, Internal Audit, and authorized leadership.
- **Blocks:** Emergency/direct-purchase path only.
- **Decision/evidence reference:** PROC-05.

## 5. Budget and financial commitment

### BUD-01, BUD-02, and BUD-08 — Budget owner and cross-unit funding

- **Question:** Who owns an approved budget allocation, and may that funding/owning unit differ from the PR's requesting unit? May one unit's PR be funded centrally or by another unit, and who approves that arrangement?
- **Why needed:** The existing `budget_lines` identify year, COA account, and planned amount but not an organizational owner. Request ownership, funding ownership, and account classification must remain distinct.
- **Suggested answer format:** Describe owner/requester/funder relationships and allowed cross-unit cases; identify the approving function and policy reference. Mark whether ownership is per budget, PR, PO, or another stage.
- **Requested confirming functions:** Finance/Budget and Accounting, Administration, Procurement, and authorized leadership.
- **Blocks:** Unit-aware budget allocation and cross-unit PR funding.
- **Decision/evidence reference:** BUD-01, BUD-02, BUD-08; existing `budget_lines` migration; workbook classification notes are not an approved owner model.

### FIN-02 / BUD-02 — Budget classification and chart of accounts

- **Question:** Which approved classification/account source should a PR or budget refer to? What is the relationship, if any, between the expenditure classification used in University budget/reporting documents and the current SU-IFMS chart of accounts?
- **Why needed:** A second classification model could duplicate or conflict with the existing hierarchical chart. Reported workbook rows are not approved SU-IFMS master data or an established mapping.
- **Suggested answer format:** Name the authoritative source and custodian; provide the current approved chart/classification and an authorized mapping or state that no mapping is approved. Distinguish expenditure category, COA account, appropriation, estimate, and approved budget.
- **Requested confirming functions:** Finance/Budget and Accounting; IT/system administration may document source provenance.
- **Blocks:** Classification mapping and budget/PR account integration.
- **Decision/evidence reference:** FIN-02, BUD-02; official-source evidence review (reported workbook findings pending verification).

### BUD-03 and BUD-04 — Availability, reservation, and commitment events

- **Question:** Is a PR budget-checked? Does any check only report availability, or does a stage reserve/pre-commit funds? What exact event first reserves funds and what exact event makes the financial commitment (approved PR, award/contract, PO approval/issue, or another event)?
- **Why needed:** Availability, reservation, and commitment have different financial effects. The commitment event also determines when a USD rate snapshot may be required.
- **Suggested answer format:** For each stage, select no check / availability check / pre-commitment / binding reservation / commitment; specify event, amount basis, authorized function, and policy reference. Provide an ordered lifecycle if stages differ.
- **Requested confirming functions:** Finance/Budget and Accounting, Procurement/General Contracts, and authorized leadership.
- **Blocks:** Budget controls, reservation ledger, commitment records, and committed USD processing.
- **Decision/evidence reference:** BUD-03, BUD-04, FX-01; consolidated specification notes that the first binding reservation point remains unresolved.

### BUD-05 — Release of unused funds

- **Question:** When a PR, sourcing award, contract, or PO is reduced, withdrawn, or cancelled, when and by whom are unused reserved/committed funds released? What evidence and approvals are required?
- **Why needed:** A cancellation must not silently erase a reservation or leave an overstated commitment.
- **Suggested answer format:** Provide stage-specific release trigger, responsible approver/recorder, calculation basis for unused balance, and reference. Identify partial reduction rules.
- **Requested confirming functions:** Finance/Budget and Procurement/General Contracts, with Internal Audit reviewing controls.
- **Blocks:** Safe cancellation/reduction after budget reservations exist.
- **Decision/evidence reference:** BUD-05, PR-18.

### BUD-09 — Multiple budget allocations

- **Question:** May one PR/PO draw from more than one budget allocation? If yes, is allocation recorded per document, line, quantity, or another level? May allocations span units/funds?
- **Why needed:** Allocation cardinality changes validation, reporting, partial fulfillment, and reversals; adding a single budget-line reference without this answer may require retrofit.
- **Suggested answer format:** Select one allocation per document / multiple per document / multiple per line / other; state allowed cross-fund/unit combinations and cite policy.
- **Requested confirming functions:** Finance/Budget, Procurement/General Contracts, and authorized leadership.
- **Blocks:** Split-funded transactions; a single-allocation design should not be assumed until confirmed.
- **Decision/evidence reference:** BUD-09, BUD-08.

## 6. PR-to-PO, receiving, and acceptance

### PR-19 — PR-to-PO relationship and lineage

- **Question:** Which relationships are permitted: one PR to one PO, one PR to several POs, several PRs to one PO, or a combination? Is lineage recorded by document, line, or both, including partial awards and split quantities/costs?
- **Why needed:** Relationship cardinality determines how request ownership, sourcing, budget, and historical reporting flow to supplier POs.
- **Suggested answer format:** Select permitted patterns and provide examples for split/aggregate/partial cases; identify the approved event that creates the link and required attribution.
- **Requested confirming functions:** Procurement/General Contracts, Finance/Budget, Legal Affairs/Contracts, and Internal Audit.
- **Blocks:** PR sourcing completion and PO linkage/conversion.
- **Decision/evidence reference:** PR-19; approved architecture keeps PR and PO as separate records.

### PROC-07 — Receipt and acceptance

- **Question:** Which function records goods receipt or service acceptance? When is technical acceptance required, who verifies it, and must receiving be independent of the requester or PO creator? What minimum evidence proves receipt/acceptance?
- **Why needed:** Receipt is a separate control stage and may affect partial fulfillment, invoice matching, budget conversion, and payment eligibility.
- **Suggested answer format:** Provide responsible function(s), required independence rules, category-specific technical checks, receipt/acceptance evidence, and official references.
- **Requested confirming functions:** Central Stores/receiving, requesting units, Procurement/General Contracts, Engineering and Projects where applicable, Finance, and Internal Audit; actual authority to be confirmed.
- **Blocks:** Receiving/acceptance, partial fulfillment, and downstream matching.
- **Decision/evidence reference:** PROC-07, BUD-06, ACC-01.

## 7. Audit, controls, and FX exceptions

### AUD-02 — Procurement audit/evidence events

- **Question:** Which lifecycle events and supporting evidence must be retained immutably for PR creation/editing/submission, sourcing, evaluation/award, approval, PO issue/amendment, receipt, and budget reservation/release? Must changes to organizational units or memberships that affect access/financial ownership also retain source and approval evidence? Who may review the records?
- **Why needed:** Repository accounting and exchange-rate audit behavior does not define a procurement audit contract. Corrections and decisions need a reviewable history.
- **Suggested answer format:** Provide an event/evidence checklist, required actor/time/before-after/reason fields, authorized audit readers, and policy/records reference.
- **Requested confirming functions:** Internal Audit, Procurement/General Contracts, Finance, IT security, and Legal/Records; approving authority to be stated.
- **Blocks:** Mutable procurement lifecycle and audit access design.
- **Decision/evidence reference:** AUD-02, AUD-03; source-evidence review reports financial documents but does not define a digital event taxonomy.

### AUD-04 — Internal Audit review timing

- **Question:** Does Internal Audit conduct post-audit, pre-review for specified cases, risk/threshold-based review, or a combination? Does any review hold a transaction before commitment, PO issue, or payment?
- **Why needed:** A pre-review gate changes workflow and authority; audit participation must not be inferred from source documents or assigned as approval by default.
- **Suggested answer format:** Select post-audit / pre-review / selected-risk review / combination; specify trigger, stage, escalation, and whether it is advisory or a formal gate. Cite policy.
- **Requested confirming functions:** Internal Audit leadership and authorized University leadership, with Finance and Procurement/General Contracts.
- **Blocks:** Audit workflow gates; does not block general auditability.
- **Decision/evidence reference:** AUD-04; official-source evidence review leaves timing unresolved.

### PROC-08 — Separation of duties

- **Question:** Which combinations of requester, budget reviewer, sourcing evaluator, approver, receiver, invoice verifier, accountant, payment authorizer/executor, and auditor are prohibited or require an independent compensating review?
- **Why needed:** The approved design separates duties and bars final self-approval, but Soran-specific incompatibilities and exceptions are not defined.
- **Suggested answer format:** Provide a role/function conflict matrix; identify permitted exceptions, compensating controls, approval authority, and effective date. Do not rely on job titles without an approved authority reference.
- **Requested confirming functions:** Internal Audit and authorized leadership, with Finance, Procurement, Administration, and Legal Affairs/Contracts.
- **Blocks:** Production workflow permissions and assignment of approval/review capabilities.
- **Decision/evidence reference:** PROC-08, PROC-02; approved specification direction that creators cannot finally approve their own transactions.

### AUD-01 — Evidence retention

- **Question:** What retention period and legal/records reference apply to PR, sourcing, contract, receipt, budget, and audit evidence? Are legal holds or archival requirements applicable?
- **Why needed:** Retention affects whether records can be edited, deleted, archived, or purged and is needed before destructive lifecycle behavior.
- **Suggested answer format:** Provide schedule by record class, triggering date, legal/order reference, hold process, and responsible records custodian.
- **Requested confirming functions:** Legal Affairs/Contracts, Records/Archives if applicable, Internal Audit, Finance, Procurement, and IT; authority to confirm the schedule must be identified.
- **Blocks:** Deletion/purge and final records lifecycle policy.
- **Decision/evidence reference:** AUD-01; source-evidence notes support preservation but do not establish a retention period.

### FX-01 and FX-02 — USD rate at commitment

- **Question:** At the University-approved financial commitment stage, which USD-to-IQD rate source/type applies, and which Finance/Treasury authority approves or certifies that rate for the transaction? At what exact event must the rate and its source be frozen on the record?
- **Why needed:** The repository has an append-only exchange-rate source registry but no operational/current/approved rate-selection policy. Draft PRs/POs do not select a rate; a commitment snapshot must not use an arbitrary registry row.
- **Suggested answer format:** Name source and rate type; responsible approving function; effective date/time convention; commitment event; required evidence/reference. If stage-specific rules apply, list them. Cite policy/order and effective date.
- **Requested confirming functions:** Finance/Accounting and Treasury where applicable, Procurement/General Contracts, and authorized leadership.
- **Blocks:** USD commitment snapshot and committed IQD-equivalent reporting; no FX selection is requested for draft records.
- **Decision/evidence reference:** FX-01, FX-02, FX-04, BUD-04; currency foundation plan and local validation report.

## Response sheet

Complete one row for each decision ID. For a joint question carrying multiple IDs, record the approved answer under each relevant ID or cross-reference the complete answer in the notes. Do not leave an apparent approval implicit: identify the confirming/approving function, governing reference, and effective date. If unresolved, write “not decided” and name the responsible function and expected decision date.

| Decision ID | Approved answer | Approving/confirming function | Policy/order/reference | Effective date | Approver name/title (if appropriate) | Notes/conditions |
|---|---|---|---|---|---|---|
| ORG-01 |  |  |  |  |  |  |
| ORG-09 |  |  |  |  |  |  |
| ORG-12 |  |  |  |  |  |  |
| ORG-10 |  |  |  |  |  |  |
| ORG-18 |  |  |  |  |  |  |
| PR-01 |  |  |  |  |  |  |
| PR-02 |  |  |  |  |  |  |
| PR-03 |  |  |  |  |  |  |
| PR-04 |  |  |  |  |  |  |
| PR-05 |  |  |  |  |  |  |
| PR-06 |  |  |  |  |  |  |
| PR-08 |  |  |  |  |  |  |
| PR-09 |  |  |  |  |  |  |
| PR-10 |  |  |  |  |  |  |
| PR-11 |  |  |  |  |  |  |
| PR-12 |  |  |  |  |  |  |
| PR-13 |  |  |  |  |  |  |
| PR-14 |  |  |  |  |  |  |
| PR-15 |  |  |  |  |  |  |
| PR-16 |  |  |  |  |  |  |
| PR-17 |  |  |  |  |  |  |
| PR-18 |  |  |  |  |  |  |
| PR-19 |  |  |  |  |  |  |
| PROC-01 |  |  |  |  |  |  |
| PROC-02 |  |  |  |  |  |  |
| PROC-03 |  |  |  |  |  |  |
| PROC-04 |  |  |  |  |  |  |
| PROC-05 |  |  |  |  |  |  |
| PROC-06 |  |  |  |  |  |  |
| PROC-07 |  |  |  |  |  |  |
| PROC-08 |  |  |  |  |  |  |
| BUD-01 |  |  |  |  |  |  |
| BUD-02 |  |  |  |  |  |  |
| BUD-03 |  |  |  |  |  |  |
| BUD-04 |  |  |  |  |  |  |
| BUD-05 |  |  |  |  |  |  |
| BUD-08 |  |  |  |  |  |  |
| BUD-09 |  |  |  |  |  |  |
| FIN-02 |  |  |  |  |  |  |
| AUD-01 |  |  |  |  |  |  |
| AUD-02 |  |  |  |  |  |  |
| AUD-03 |  |  |  |  |  |  |
| AUD-04 |  |  |  |  |  |  |
| FX-01 |  |  |  |  |  |  |
| FX-02 |  |  |  |  |  |  |
| FX-04 |  |  |  |  |  |  |

## Boundary of this request

This request does not decide or authorize implementation. It does not request detailed accounting journals, tax/withholding rules, supplier banking, or payment workflow design; those require separate decisions unless University reviewers identify them as prerequisites. It does not seed organizational units, memberships, expenditure classifications, permissions, or roles. Answers should be reviewed and recorded through the University's approved decision process before SU-IFMS implementation planning resumes.
