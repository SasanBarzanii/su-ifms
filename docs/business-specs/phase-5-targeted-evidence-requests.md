# SU-IFMS Phase 5 Targeted Evidence Requests

## 1. Purpose

This package requests the smallest set of existing institutional records needed to establish a safe basis for organizational membership, unit-owned Purchase Requisitions (PRs), draft access/submission, and initial budget controls. It is designed to minimize unnecessary escalation and does not ask a University Council or Board to decide matters unless an authoritative instrument reserves them there.

Use this order when gathering answers:

1. **Request existing evidence first:** an approved order, delegation, form, register, procedure, system record, or instruction.
2. **Confirm current operational practice** with the function that maintains or uses the records, where documents are incomplete or do not describe actual handling.
3. **Seek a new institutional decision only if no controlling evidence exists** and an operational rule is genuinely needed. Route it to the lowest authority empowered by existing instruments; do not assume it is a Council/Board matter.

SU-IFMS has technical foundations for suppliers/draft POs, IQD/USD exchange-rate source records, and generic organizational identity. These are not complete operational production workflows. The 2016 KRG Public Procurement Regulation provides procurement-stage requirements, including need/specification/cost and budget-availability inputs before bidding documents if applicable. Soran University is listed as a Ministry-connected higher-education institution and universities in the statutory category have legal personality and financial/administrative autonomy. The sources reviewed do not establish that the KRG procurement instruments apply to Soran, the current University delegations, or internal PR rules. The 2024 KRG instruction's catalog entry is known, but its operative text remains unverified. See the [KRG current-authority research](../agent-reports/phase-5-krg-current-authority-research.md) and [procurement regulation assessment](../agent-reports/phase-5-krg-procurement-regulation-assessment.md).

## 2. Evidence-request matrix

“Existing evidence to request” is the preferred first step. A “new decision” is indicated only if no controlling rule or established practice can be evidenced. In every case, the precise office name is **to be identified** where the repository does not establish it.

### Organization and staff assignment

#### ORG-01 / ORG-09 — organizational and staff-assignment source

- **Remaining fact/rule:** Which approved source identifies University units and staff-to-unit assignments; who maintains/certifies the source and changes?
- **Official evidence established:** Law No. 9 of 2014 lists Soran University among institutions connected to the Ministry of Higher Education. The reviewed sources do not name Soran's operational organization or membership system/custodian.
- **Request first:** Approved organization structure/unit register; source-system or official register description; stewardship/approval order; blank export or data dictionary if available.
- **Lowest plausible first function:** Administration / organization-record custodian; HR / staff-record custodian. Exact office name to be identified.
- **Secondary function:** IT/system administration only to identify systems, identifiers, or existing exports.
- **Legal Affairs validation:** Only if the source's approval authority, status, or conflict with another order is unclear.
- **New decision appears necessary:** Not until existing source and control documents have been checked. If no official source/custodian exists, an authorized University authority must establish one.
- **Escalation condition:** Conflicting structures, unclear approval, or no accountable source owner.
- **SU-IFMS must not assume:** Public chart pages are complete master data; HR is already the approved source; user RBAC roles equal unit membership.

#### ORG-12 — start/end of unit assignment

- **Remaining fact/rule:** Which personnel event and official date starts or ends assignment to a unit; how are corrections or delayed records handled?
- **Official evidence established:** The KRG Higher Education law establishes University governance, but no reviewed source defines SU-IFMS staff-unit assignment effective dates. The University law does not make `recorded_at` an effective date.
- **Request first:** Appointment, transfer, secondment, reassignment, acting-assignment, leave/return and termination instruments relevant to unit assignment, plus any applicable rule specifying controlling dates.
- **Lowest plausible first function:** HR / staff-record custodian. Exact office name to be identified.
- **Secondary function:** Administration / organization-record custodian if unit placement is approved separately from personnel action.
- **Legal Affairs validation:** If instruments conflict or the effective-date authority is unclear.
- **New decision appears necessary:** Only if existing instruments do not provide an operationally usable event/date rule.
- **Escalation condition:** Conflicting instruments, retroactive action, or absence of a controlling date rule.
- **SU-IFMS must not assume:** Employment date equals unit-assignment date; record-entry date equals effective date; timezone or inclusive/exclusive interval rules.

#### ORG-10 — simultaneous assignments/memberships

- **Remaining fact/rule:** Can a staff member have more than one simultaneous unit assignment, and what distinguishes substantive assignment from temporary/acting/service assignments?
- **Official evidence established:** No reviewed procurement or higher-education source sets this rule.
- **Request first:** Existing assignment registers and relevant orders/policies showing how concurrent, temporary, acting, or shared assignments are recorded.
- **Lowest plausible first function:** HR / staff-record custodian. Exact office name to be identified.
- **Secondary function:** Administration / organization-record custodian if assignments are tracked outside HR records.
- **Legal Affairs validation:** Only where a cited order's authority or interpretation is disputed.
- **New decision appears necessary:** Only if no controlling rule exists and the distinction is needed for membership records or access.
- **Escalation condition:** Existing records demonstrate multiple forms but no authorized way to distinguish their meaning.
- **SU-IFMS must not assume:** One unit per person; a “primary unit”; all assignments count as financial membership or access.

#### ORG-18 / PR-02 / PR-03 — PR owner, creator membership, on-behalf authority

- **Remaining fact/rule:** Which unit owns a PR; must the creator be assigned to that unit; may a person create for another unit, and what instrument authorizes it?
- **Official evidence established:** KRG Regulation No. 2 of 2016 Article 4 treats procurement requisitions and beneficiaries as planning inputs, if applicable, but does not set Soran's internal PR ownership, membership, or on-behalf rule. Membership, hierarchy, capability, budget ownership, and procurement authority remain separate.
- **Request first:** Current requisition forms/procedures; delegated-authority orders; unit request/funding instructions; records showing how requester, beneficiary, owning unit, and funder are currently distinguished.
- **Lowest plausible first function:** Procurement / Contracts, with Administration/HR for assignment records and Finance / Budget for owner/funder distinctions. Exact offices to be identified.
- **Secondary function:** Requesting-unit representatives only to explain established practice.
- **Legal Affairs validation:** Yes, if relying on a delegation/order or where the authority to approve on-behalf acts is uncertain.
- **New decision appears necessary:** Possibly, but only if existing evidence does not establish owner/creator rules. Separate the operational owner rule from permission design.
- **Escalation condition:** No source identifies an owner, creator eligibility, or delegated on-behalf scope; or sources conflict.
- **SU-IFMS must not assume:** Requester equals owner or funder; any membership grants PR-create permission; hierarchy grants descendant access; a manager title confers authority.

### Purchase Requisition record and lifecycle

#### PR-01 — who may prepare/create a draft

- **Remaining fact/rule:** Which staff/function may initiate a draft PR, and are there limits by unit, transaction type, or assignment?
- **Official evidence established:** Regulation Article 67 concerns procurement-department functions, not eligibility to create an internal Soran PR. [Article 67](https://archive.gov.krd/mop/www.mop.gov.krd/resources/MoP%20Files/PDF%20Files/companies_classification/english_forms/Public%20Procurement%20Regulation%20No%20%5B2%5D%20of%202016.pdf#page=58).
- **Request first:** Existing procurement requisition form/instructions, initiation permissions or delegation orders, and any written distinction between preparing, submitting, reviewing, and approving.
- **Lowest plausible first function:** Procurement / Contracts. Exact office name to be identified.
- **Secondary function:** Administration/HR for covered staff population; IT/security later for existing technical identity constraints.
- **Legal Affairs validation:** If authority derives from delegation or applicability is in question.
- **New decision appears necessary:** Only if existing policy/process leaves creator eligibility open.
- **Escalation condition:** No approved procedure or delegation answers who can initiate a purchase request.
- **SU-IFMS must not assume:** `procurement.create` for suppliers/POs automatically authorizes PR creation; procurement staff alone may initiate; every authenticated user may initiate.

#### PR-08 — minimum PR header

- **Remaining fact/rule:** What information is needed at draft save versus submission?
- **Official evidence established:** Regulation Article 4 requires specified planning, cost, allocation and approval inputs before bidding documents, if applicable; it does not prescribe Soran's internal PR header. [Article 4](https://archive.gov.krd/mop/www.mop.gov.krd/resources/MoP%20Files/PDF%20Files/companies_classification/english_forms/Public%20Procurement%20Regulation%20No%20%5B2%5D%20of%202016.pdf#page=9).
- **Request first:** Blank current PR/requisition forms, user guidance, procedure or checklist; identify which fields are draft-only, submission-required, or later procurement-stage information.
- **Lowest plausible first function:** Procurement / Contracts. Exact office name to be identified.
- **Secondary function:** Finance / Budget for budget-related fields; Records custodian if attachments/evidence requirements exist.
- **Legal Affairs validation:** Only if a controlling instrument's scope/authority is unclear.
- **New decision appears necessary:** Only for fields/stages not specified in existing form or procedure.
- **Escalation condition:** Conflicting forms or no controlling minimum fields.
- **SU-IFMS must not assume:** PO/supplier fields belong on a PR; a field required before bidding must be required to save a draft.

#### PR-09 — minimum lines and line-count gate

- **Remaining fact/rule:** Which line details are required and whether a line is needed to save a draft or only to submit it?
- **Official evidence established:** Regulation Article 4(3), if applicable, requires accurate need/specification and planning cost/budget information for goods/non-consultancy requisitions before bidding documents. It does not set a draft-line contract or draft-save gate. [Article 4(3)](https://archive.gov.krd/mop/www.mop.gov.krd/resources/MoP%20Files/PDF%20Files/companies_classification/english_forms/Public%20Procurement%20Regulation%20No%20%5B2%5D%20of%202016.pdf#page=10).
- **Request first:** Blank requisition forms, line schedules, guidance for specifications and evidence, and the existing validation/checklist by stage.
- **Lowest plausible first function:** Procurement / Contracts. Exact office name to be identified.
- **Secondary function:** Requesting-unit technical users; Stores/receiving only if existing practice requires line data for downstream identification.
- **Legal Affairs validation:** Only if the required contents are claimed to follow a binding instrument whose applicability is uncertain.
- **New decision appears necessary:** Only on line fields or save/submission timing absent from existing procedure.
- **Escalation condition:** Forms or practice disagree on minimum line content or line-count gate.
- **SU-IFMS must not assume:** A submitted PR may have zero lines; every line must have price/category/supplier; draft-save and submission gates are identical.

#### PR-10 / PR-11 — quantity precision and unit of measure

- **Remaining fact/rule:** Whether fractional quantities are used, their needed precision, and the operational method/source for units of measure.
- **Official evidence established:** Regulation Article 6 supports objective procurement specifications and standard terms where available; it does not define quantity precision or a University UOM catalog. [Article 6](https://archive.gov.krd/mop/www.mop.gov.krd/resources/MoP%20Files/PDF%20Files/companies_classification/english_forms/Public%20Procurement%20Regulation%20No%20%5B2%5D%20of%202016.pdf#page=12).
- **Request first:** Existing blank forms, procurement specification/UOM guidance, standard terms or catalogs actually used, and sample blank schedules.
- **Lowest plausible first function:** Procurement / Contracts. Exact office name to be identified.
- **Secondary function:** Stores/receiving or requesting technical units only where their existing procedures determine units or quantity representation.
- **Legal Affairs validation:** No, unless the guidance is a claimed legal requirement and applicability is disputed.
- **New decision appears necessary:** Only if no operational convention/catalog exists and a controlled choice is needed.
- **Escalation condition:** Categories use incompatible units/precision or no steward can confirm additions.
- **SU-IFMS must not assume:** Whole quantities only; arbitrary decimal places; a fixed type list; a particular catalog is official because it is used in one form.

#### PR-12 / PR-13 / PR-14 — draft estimates, precision, and totals

- **Remaining fact/rule:** Whether internal draft estimates are allowed; if so, their meaning/evidence, precision and whether a draft total is shown or used.
- **Official evidence established:** Regulation Article 4 requires an updated estimated procurement cost before bidding documents, if applicable; it does not make estimated unit prices mandatory or permissible in an internal draft, nor define SU-IFMS decimal/rounding behavior. [Article 4](https://archive.gov.krd/mop/www.mop.gov.krd/resources/MoP%20Files/PDF%20Files/companies_classification/english_forms/Public%20Procurement%20Regulation%20No%20%5B2%5D%20of%202016.pdf#page=9). IQD is the approved base/reporting currency and IQD/USD are initial transaction currencies; no operational FX-selection policy exists.
- **Request first:** Existing estimate fields/forms, cost-estimating instructions, price quotation/estimate guidance, approved monetary precision/rounding convention used at this stage.
- **Lowest plausible first function:** Procurement / Contracts for estimate practice; Finance / Budget or Accounting for monetary precision/rounding. Exact office names to be identified.
- **Secondary function:** None unless existing estimate calculations are maintained by another named function.
- **Legal Affairs validation:** Only if the answer relies on a binding procurement or financial rule.
- **New decision appears necessary:** Only if no evidence governs whether draft estimates/totals exist or their use.
- **Escalation condition:** Existing forms or calculations conflict with finance rules or currency handling.
- **SU-IFMS must not assume:** Estimate equals quotation, approved price, budget or commitment; prices/totals are required on a draft; IQD whole-unit rounding; a rate must be selected for a draft; a draft amount triggers FX commitment.

#### PR-04 / PR-05 / PR-06 — draft visibility

- **Remaining fact/rule:** Who can see a draft: creator, colleagues in the owning unit, Procurement/Contracts, or others; under what purpose and conditions?
- **Official evidence established:** KRG procurement file and bidder rules govern later procurement proceedings, not the audience for an internal unsubmitted draft. The priority-sheet decision remains internal.
- **Request first:** Existing confidentiality/access instructions, paper/electronic draft circulation practice, and any access rules attached to current requisition forms/systems.
- **Lowest plausible first function:** Procurement / Contracts for intake/access practice; requesting-unit or Administration function for draft circulation. Exact office names to be identified.
- **Secondary function:** IT/security after the intended business audience is evidenced.
- **Legal Affairs validation:** If confidentiality or records rules are cited or conflict.
- **New decision appears necessary:** Likely only if no controlling access rule or established practice exists.
- **Escalation condition:** Different functions claim access authority or practice cannot be evidenced.
- **SU-IFMS must not assume:** Same-unit colleagues can see drafts; Procurement sees drafts before submission; any procurement view capability implies PR draft access; parent-unit access.

#### PR-15 — draft edit, withdrawal, deletion, correction

- **Remaining fact/rule:** Who can make each draft change/action and whether any change record must be preserved?
- **Official evidence established:** Regulation Article 80 governs contract modification after award; it does not control internal draft PR editing. [Article 80](https://archive.gov.krd/mop/www.mop.gov.krd/resources/MoP%20Files/PDF%20Files/companies_classification/english_forms/Public%20Procurement%20Regulation%20No%20%5B2%5D%20of%202016.pdf#page=67).
- **Request first:** Existing requisition correction/withdrawal procedure, paper form handling, change logs or record-retention instructions.
- **Lowest plausible first function:** Procurement / Contracts, with Records / archive custodian only where retention/history is addressed. Exact office names to be identified.
- **Secondary function:** Requesting-unit function for who currently makes draft corrections.
- **Legal Affairs validation:** If rules require retention or authorization and authority is uncertain.
- **New decision appears necessary:** Only if no process distinguishes edit, withdrawal, deletion, and correction.
- **Escalation condition:** Proposed deletion conflicts with retention or procurement-file requirements.
- **SU-IFMS must not assume:** Drafts may be hard-deleted; creator has exclusive edit rights; corrections need no history; deletion equals cancellation.

#### PR-16 — formal submission and handoff

- **Remaining fact/rule:** What act constitutes submission, who may submit, and which function receives/acts on it next?
- **Official evidence established:** Regulation Articles 5 and 28 cover written procurement communications and bidder bid submission, not internal PR submission. Article 4 sets planning prerequisites before bidding documents only if applicable.
- **Request first:** Current procurement intake procedure, blank form submission instructions, acknowledgment/receipt practice, and routing/checklists.
- **Lowest plausible first function:** Procurement / Contracts, as likely intake function but exact office name and mandate are to be identified.
- **Secondary function:** Finance / Budget only to establish an existing budget-check handoff; requesting units to confirm current submission practice.
- **Legal Affairs validation:** If a formal order/delegation defines submission effect or is disputed.
- **New decision appears necessary:** If existing process does not define the submission event or receiver.
- **Escalation condition:** No receiving function or inconsistent handoff sequence can be established.
- **SU-IFMS must not assume:** A button/status creates legal submission; Procurement receives every PR; submission authorizes sourcing or commits funds.

#### PR-17 — changes after submission

- **Remaining fact/rule:** Whether submitted content freezes, returns for correction, or may be amended in a controlled manner; who authorizes and what record remains.
- **Official evidence established:** Contract variations under Regulation Article 80 apply to a later contract stage, not internal submitted PR content. Procurement evidence rules support records for covered proceedings but do not set the internal correction pathway.
- **Request first:** Submitted requisition return/correction/amendment instructions, annotated blank/withdrawn forms if available, versioning/records procedure.
- **Lowest plausible first function:** Procurement / Contracts. Exact office name to be identified.
- **Secondary function:** Finance / Budget if an existing change affects availability or reservation; Records / archive custodian if version preservation is governed there.
- **Legal Affairs validation:** If a formal approval/order is cited or the effect on a submitted record is unclear.
- **New decision appears necessary:** Only where existing rules do not define mutation/return and preservation.
- **Escalation condition:** Evidence suggests reviewed content can change without a controlled record or no one owns corrections.
- **SU-IFMS must not assume:** Submitted rows remain mutable; submitted PRs are immutable without a correction path; return resets all approvals; contract variation rules apply to a PR.

### Budget and finance

#### BUD-01 / BUD-02 / BUD-08 — budget owner, model, cross-unit funding

- **Remaining fact/rule:** Which approved unit/function owns the budget, where ownership is documented, whether that differs from requesting unit, and what cross-unit/central funding is allowed.
- **Official evidence established:** Regulation Article 4 requires allocation availability confirmed by the specialized authority before bidding-document preparation, if applicable; it does not assign unit ownership or funding relationships. Existing repository `budget_lines` reference financial year and chart-of-accounts account, not organizational owner. The KRG Finance Ministry law identifies budget functions but no Soran allocation model.
- **Request first:** Current approved budget structure/cost-centre register, appropriations/allocation records, budget instructions, and existing cross-unit funding approvals/rules.
- **Lowest plausible first function:** Finance / Budget. Exact office name to be identified.
- **Secondary function:** Accounting for how ownership/funding is reflected in records; Procurement / Contracts if existing request forms distinguish beneficiary/owner.
- **Legal Affairs validation:** Only where an order or delegation governs allocation authority or sources conflict.
- **New decision appears necessary:** If no approved ownership or cross-unit funding rule exists and unit-attributed PRs are intended.
- **Escalation condition:** No documented owner/funder rule, or one transaction is recorded differently across units.
- **SU-IFMS must not assume:** Requesting unit owns the budget; `budget_lines` imply an organizational owner; a workbook classification is a budget allocation; cross-unit funding is allowed/prohibited absent evidence.

#### BUD-03 / BUD-04 — budget check, reservation, commitment

- **Remaining fact/rule:** For each stage, what constitutes an availability check, reservation/pre-commitment, binding financial commitment, and payment? Identify triggers, responsible functions, and amounts.
- **Official evidence established:** Regulation Article 4 sets budget-availability confirmation before tender documents if applicable; it does not identify a PR reservation or commitment event. KRG Ministry of Finance and Economy Law No. 5 of 2010 Articles 8–9 allocate budget-instruction and accounting/control functions; they do not specify Soran's event. Regulation Article 74 addresses later contract payment, distinct from commitment. [Regulation Article 4](https://archive.gov.krd/mop/www.mop.gov.krd/resources/MoP%20Files/PDF%20Files/companies_classification/english_forms/Public%20Procurement%20Regulation%20No%20%5B2%5D%20of%202016.pdf#page=9), [Finance Ministry Law](https://legislation.krd/law-detail/?id=3406).
- **Request first:** Current budget availability procedure; reservation/pre-commitment ledger or procedure; accounting policy for commitment recognition; expenditure/payment instructions; applicable annual budget implementation rules and Soran financial delegations.
- **Lowest plausible first function:** Finance / Budget for availability/reservation; Accounting for commitment recognition and payment recording. Exact office names to be identified.
- **Secondary function:** Procurement / Contracts only to confirm corresponding procurement-stage events. KRG Finance and Economy Ministry function only if current annual rules or an external financial power is needed.
- **Legal Affairs validation:** Yes where authority/delegation or applicability determines binding effect; not to define accounting recognition.
- **New decision appears necessary:** If existing instructions do not distinguish the events or identify their effect.
- **Escalation condition:** Budget, procurement, and accounting records identify different first commitment events or no authorized function can resolve the difference.
- **SU-IFMS must not assume:** Budget check equals reservation; reservation equals accounting commitment; approved PR, award, PO, contract, invoice, or payment is the event absent evidence; payment authorizes or creates commitment.

## 3. HR / Administration evidence request

**Subject: Existing organizational and staff-assignment records for SU-IFMS Phase 5**

Please provide copies or links to the current approved records below. Blank registers/exports are preferred; personal data should be minimized for initial review. If an item is not maintained by your function, please identify the record custodian rather than creating a new rule.

1. The approved organizational structure and current unit register, including any official unit identifier/code and the source/office that certifies changes. **Could inform:** ORG-01, ORG-09, ORG-18.
2. The authoritative source or procedure used for staff-to-unit assignments, and a current or appropriately de-identified assignment extract showing how the assignment and unit identifiers are represented. **Could inform:** ORG-01, ORG-09, ORG-10, ORG-18, PR-02.
3. Existing appointment, transfer, secondment, reassignment, acting-assignment, leave/return and other relevant personnel instruments or rules that specify when a unit assignment begins or ends; include the controlling date convention if stated. **Could inform:** ORG-12, ORG-10, PR-02, PR-03.
4. Existing rules or representative records showing whether simultaneous assignments to multiple units are recorded and how concurrent, temporary or acting assignments are distinguished. **Could inform:** ORG-10, ORG-12, PR-02.
5. Any written delegation/acting-authority instruments or established record used when a person acts for, or handles a request on behalf of, another unit. Please identify scope, approver and duration only as stated in the record. **Could inform:** PR-03, ORG-18; it does not by itself establish PR permission.

Please identify the exact office name and role of the records custodian, source owner and certifying authority, and note each document's date/current status. This request asks for existing records and operational custodianship, not for HR/Administration to decide procurement policy.

## 4. Procurement / Contracts evidence request

**Subject: Existing procurement requisition forms and procedures for SU-IFMS Phase 5**

Please provide the current blank forms, instructions and procedures used to initiate and receive purchase/procurement requisitions. Blank templates are preferred; confidential completed procurements are not requested. If an item is held elsewhere, please identify the custodian.

1. Current purchase/procurement requisition forms, line schedules, field guides and any distinction between draft, submitted, reviewed and later sourcing documents. **Could inform:** PR-01, PR-08, PR-09, PR-12/13/14.
2. Procedures for preparing, submitting, receiving, acknowledging, routing, reviewing, returning or rejecting a requisition; include the function that receives it and any completeness checklist. **Could inform:** PR-01, PR-04/05/06, PR-16, PR-17.
3. Existing orders/delegations identifying who may initiate, submit or act for another unit, and any limits on those acts. **Could inform:** PR-01, ORG-18, PR-02, PR-03, PR-16.
4. Procedures governing correction, editing, withdrawal, deletion, cancellation or amendment before sourcing begins, including what record of the prior version/action is retained. **Could inform:** PR-15, PR-17, PR-16.
5. Specification, quantity, unit-of-measure and cost-estimate guidance/catalogs actually used for requisitions; include blank examples or approved terms where available. **Could inform:** PR-09, PR-10, PR-11, PR-12, PR-13, PR-14.
6. Current procurement forms/templates, committee/contracting delegations relevant to receipt of a requisition, and KRG public-contract instructions or Ministry circulars already circulated to the University, especially any copy of Instruction No. 1 of 2024 or consolidated instructions. **Could inform:** PR-01, PR-08/09/10/11, PR-16/17; broader PROC-01/02/03/04/06 and applicability evidence.

For each item, please state document title, issuing/approving function, date/version, whether it remains in use, and the exact office name of the custodian (to be identified if not known). This request does not ask Procurement/Contracts to set new thresholds or create new policy.

## 5. Finance / Budget / Accounting evidence request

**Subject: Existing budget, reservation and accounting records relevant to purchase requests**

Please provide the current approved instructions, blank forms or record descriptions for the items below. Please distinguish budget availability, reservation/pre-commitment, financial commitment and payment; do not treat them as the same event unless an existing instrument explicitly does so.

1. Budget ownership/cost-centre structure and the approved appropriation/allocation records or instructions that identify the owning/funding unit, where one is recorded. **Could inform:** BUD-01, BUD-02, BUD-08, ORG-18.
2. Existing rules/approvals for funding a request from a unit, central allocation or another unit, including any conditions and who approves it. **Could inform:** BUD-01, BUD-08, ORG-18.
3. Budget-availability check procedure: when it occurs, what it checks, the amount/status returned, and whether it merely reports availability. **Could inform:** BUD-03, BUD-04, PR-08/16.
4. Any reservation/pre-commitment record or procedure: the event that creates it, responsible function, amount basis and release/cancellation treatment. **Could inform:** BUD-03, BUD-04.
5. Accounting policy/instructions identifying when a financial commitment is recognized and how it differs from availability, reservation, award/contract, PO, invoice and payment. Please provide authority and examples/forms rather than a newly inferred event. **Could inform:** BUD-04, PR-16/17, FX-01 (stage only).
6. Current expenditure and financial-power delegations, applicable annual budget implementation instructions used by the University, and any KRG Finance and Economy Ministry instruction incorporated into local practice. **Could inform:** BUD-01/02/03/04/08, PR-16, broader PROC-01/02.
7. Only if draft estimates are currently used: the approved IQD/USD input precision, total-calculation and rounding convention for that stage, and whether an exchange-rate snapshot is required then. If not used in drafts, please identify the stage at which an approved rate becomes necessary. **Could inform:** PR-12/13/14, FX-01/FX-06, BUD-04.

Please identify the exact Finance/Budget and Accounting office names and record custodians (to be identified where unknown), plus the source, date/version and current status of each rule. The request is not asking these functions to design new software fields.

## 6. Legal Affairs evidence request

**Subject: Existing legal authority and procurement applicability instruments for SU-IFMS Phase 5**

Please identify and provide the controlling instruments or official correspondence below, or identify the function that holds them. The purpose is to identify authority and applicable rules, not to create operational PR or accounting procedures.

1. Existing Soran University orders/delegations governing procurement, financial authority, contract/PO approval or signature, including any sub-delegation and effective date. **Could inform:** PR-01/02/03/16; BUD-03/04; broader PROC-01/02/06.
2. Existing instruments defining the relevant authority of the University President, University Council, or a delegate for procurement/financial decisions. Please indicate the provision that reserves a matter to a particular body, if any. **Could inform:** PR-01/02/03/16; BUD-03/04; PROC-01/02. Do not infer Council authority absent such a provision.
3. Ministry of Higher Education or Council of Ministers orders relevant to Soran University's public/legal status, contracting authority, financial autonomy, procurement delegation or signature powers. **Could inform:** PR-01/16; BUD-03/04; PROC-01/02/03; applicability confirmation.
4. Authoritative determination/correspondence on whether and how KRG Public Procurement Regulation No. 2 of 2016 and related implementation instructions apply to Soran University, including any covered funding/contract categories. **Could inform:** PR-09/10/11/16; BUD-03/04; PROC-01/03/04/05/06/07/08; applicability boundary for all groups.
5. Authenticated copy or official source location for Instruction No. 1 of 2024 amending Instruction No. 2 of 2016, or any current consolidated KRG procurement instructions held by the University. The catalog entry is known; the operative 2024 text was not retrievable in the source review. **Could inform:** PR-09/10/11/16; BUD-03/04; PROC-01/02/03/04/05/06/07/08.
6. Any existing internal policy/order that expressly allocates authority for the remaining organizational ownership, requester eligibility, draft access, submission, or budget-control matters. **Could inform:** ORG-18; PR-01/02/03/04/05/06/15/16/17; BUD-01/02/03/04/08.

Please state the exact custodian/source and whether an instrument is current, amended or superseded. If no applicable instrument exists, please identify which function has authority to confirm or decide the matter under existing law/delegation. Legal Affairs should validate authority and provenance, not invent PR user experience, system permissions, accounting events or operational practice.

## 7. IT/security boundary

IT/security is not being asked to decide business entitlement. Consult IT/security after the controlling business authority and operating rule are established, to translate them into application visibility, authorization, role assignment, auditability and technical controls.

IT/security may identify existing identity sources, account-to-staff matching constraints, current access mechanisms, system limitations, and what technical evidence can be exported. It should not decide who may create, see, submit, approve or fund a PR unless an applicable policy expressly assigns that authority. Membership does not itself grant permission; hierarchy does not imply descendant access; a technical role is not proof of organizational assignment.

## 8. Questions to ask only if no controlling evidence exists

Ask only after the evidence requests above have been checked. These are consolidated minimum fallback questions; they do not assume that any one belongs to the University Council.

### Q1. What source and date rule governs staff-to-unit assignment?

- **Decision IDs:** ORG-01, ORG-09, ORG-12, ORG-10.
- **Proposed lowest competent function:** HR / staff-record custodian and Administration / organization-record custodian; exact office names to be identified.
- **Why documents do not answer it:** No reviewed official source establishes Soran's authoritative assignment source, assignment effective event/date, or simultaneous assignment rule.
- **Nature of answer:** Prefer operational confirmation of records already maintained. A new institutional decision is needed only for gaps in authority or ambiguous/absent effective and multiplicity rules.
- **Escalation:** Legal Affairs validates the controlling instrument; then President/delegate or other authority identified by existing orders if no rule exists. Council only if an instrument expressly reserves it.

### Q2. How are PR ownership and requester authority determined?

- **Decision IDs:** ORG-18, PR-01, PR-02, PR-03.
- **Proposed lowest competent function:** Procurement / Contracts, with HR/Administration for assignment facts and Finance / Budget where owner and funder differ; exact offices to be identified.
- **Question:** Which unit owns a PR; who may prepare/submit it; must the requester be assigned to that unit; and what existing delegation permits creation on behalf of another unit?
- **Why documents do not answer it:** KRG procurement sources regulate later procurement stages, not the internal Soran owner/creator relationship; no current Soran order was provided.
- **Nature of answer:** First confirm current form/process and delegations. New policy only if those sources leave owner or eligibility unresolved.
- **Escalation:** Legal Affairs validates delegation; route unresolved policy to the President/delegate or authority named in governing instruments, not automatically to Council.

### Q3. What is the minimum PR record and line practice?

- **Decision IDs:** PR-08, PR-09, PR-10, PR-11, PR-12, PR-13, PR-14.
- **Proposed lowest competent function:** Procurement / Contracts; Finance / Budget or Accounting only for estimate/precision rules; requesting technical units or Stores/receiving only where their forms require it.
- **Question:** Which fields are required for a draft and for submission; what line data is required and when; what quantity precision and unit method are used; and are draft estimates/totals allowed, with what meaning and precision?
- **Why documents do not answer it:** KRG Regulation Article 4 gives procurement-planning prerequisites and Article 6 specification principles, not Soran's internal draft contract; no current local forms were provided.
- **Nature of answer:** Usually operational confirmation from existing blank forms, guidance and finance conventions. New policy only for gaps that the University needs to standardize.
- **Escalation:** Relevant function lead/delegate under existing orders; Legal Affairs only for authority/applicability, not to set technical fields or rounding.

### Q4. Who can see, change, submit and correct a PR at each stage?

- **Decision IDs:** PR-04, PR-05, PR-06, PR-15, PR-16, PR-17.
- **Proposed lowest competent function:** Procurement / Contracts for intake and lifecycle; Records/archive custodian for retention/history; IT/security later for implementation. Exact office names to be identified.
- **Question:** What is the existing draft audience and edit/withdraw process; what action constitutes formal submission and who receives it; and what correction/return rule applies after submission?
- **Why documents do not answer it:** KRG bidder communication, bid-submission, procurement-file and contract-variation rules do not define internal PR draft access or submission.
- **Nature of answer:** Confirm existing circulation/intake/correction practice first. A new decision is needed only if no authorized access/submission/correction rule exists.
- **Escalation:** Legal Affairs validates records/delegation authority; then empowered President/delegate or other authority identified in policy. IT does not decide the business audience.

### Q5. Who owns/funds the budget and when do financial effects occur?

- **Decision IDs:** BUD-01, BUD-02, BUD-03, BUD-04, BUD-08.
- **Proposed lowest competent function:** Finance / Budget for allocation ownership and availability; Accounting for commitment recognition/payment distinction; Procurement / Contracts for aligned procurement stage. Exact office names to be identified.
- **Question:** Which unit/function owns and may fund an allocation; may it differ from requester; is a PR only checked or does an identified event reserve funds; what event creates accounting commitment; and which later event pays it?
- **Why documents do not answer it:** KRG Regulation Article 4 requires allocation availability before bidding documents if applicable, while the Finance Ministry law identifies budget/accounting functions; neither selects Soran's PR reservation/commitment event or owner/funder model.
- **Nature of answer:** First retrieve current allocation, budget, reservation and accounting instructions. A new financial policy decision is necessary only for ungoverned ownership/funding or event distinctions.
- **Escalation:** Finance authority/delegate under existing orders; Ministry of Finance and Economy only where current KRG rule or retained authority governs; Legal Affairs validates delegation. Council only if expressly reserved.

No fallback asks for thresholds, tender method rules, supplier awards, receiving, payments, tax, journals, retention schedules or detailed audit workflow; those remain in the master decision request for later evidence gathering.

## 9. Evidence acceptance rules

For every document or record received, log:

- source title and type (law, order, delegation, form, procedure, system record, email/verbal explanation);
- issuing/approving authority and document/order number, if available;
- issue date and effective date, if available;
- scope: covered units, staff, transactions, funds and stage;
- exact relevant article, section, page, form field or record location;
- currentness: confirmed current, amended, superseded, unknown, and the evidence for that status;
- who supplied it, their function, and date received; and
- evidence class: **authoritative evidence**, **operational evidence**, or **informal explanation**.

An informal email or verbal account may help locate a source or describe practice, but must not silently override a formal law, order, delegation or procedure. If evidence conflicts, is undated, or has unclear scope/currentness, flag it for the competent authority to resolve. Do not select one version or infer precedence by AI judgment.

## 10. Expected reduction path

The following is a route for review, not a prediction that any decision is already resolved. Mark an ID resolved only after the received evidence answers the question, is current and applicable, and its authority is confirmed.

| Evidence source | Priority groups it may reduce | What must still be checked |
|---|---|---|
| **HR / Administration** | ORG-01/09/12/10; factual parts of ORG-18/PR-02/03 | Source authority, unit identity, effective dates, simultaneous assignment meaning, and whether staff assignment has any approved relationship to PR eligibility. |
| **Procurement / Contracts** | ORG-18/PR-01/02/03; PR-08/09/10/11/12/13/14; PR-04/05/06/15/16/17 | Whether existing forms/procedures are current/approved, which stages they govern, and authority for any creator, access, submitter or correction rule. |
| **Finance / Budget / Accounting** | ORG-18 funding distinction; BUD-01/02/03/04/08; monetary part of PR-12/13/14 | Keep budget owner, availability, reservation, commitment and payment separate; identify applicable financial powers and the event documented by accounting. |
| **Legal Affairs** | Applicability/authority boundary affecting all procurement groups; delegation aspects of PR-01/02/03/16 and BUD-03/04 | Authenticate current instruments, determine scope through competent sources, identify delegations and reserved authority; do not turn legal validation into operational process design. |

After collecting records, reconcile each decision ID against the institutional decision register. If records establish current practice but not authority, retain it as operational evidence and ask the competent authority only the unresolved authority question.

## 11. Stop condition

This evidence-request package is the only deliverable. No University policy is created or inferred. No existing decision sheet, decision request, register, plan or report is modified; no software, role, permission, threshold, data, hosted service or production system is changed.
