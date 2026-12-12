# SU-IFMS Phase 6 — Proposed Accounting Policy and Workflow Baseline

Date: 2026-12-12\
Status: **Project-owner-directed proposed engineering baseline; not University-approved policy, legal advice, or a determination of statutory applicability.**

## Evidence classification

### Publicly reported facts

- Soran University publicly describes itself as a public university ([Soran public/about](https://main.soran.edu.iq/public/about)). That status alone does not establish whether each fund or activity is self-financing or government-funded.
- Soran publishes an administrative and Finance Directorate structure that includes finance functions such as Treasury, Projects and Budget ([Finance Directorate structure](https://main.soran.edu.iq/about/presidency/vice-president-for-administration-and-financial)). Organizational headings do not establish specific approval delegations.
- Soran publishes tuition schedules and payment/installment information ([tuition fees](https://main.soran.edu.iq/admission/tuition-fees)). This demonstrates fee schedules and payment windows, not the complete receivables/accounting policy.
- The IFAC Iraq profile reports different accounting systems for self-financing and government-funded public entities and reports that IPSAS has not been adopted at jurisdiction level ([IFAC Iraq country profile](https://www.ifac.org/about-ifac/membership/profile/iraq)). This is a secondary profile and is not a classification of Soran University or each funding stream.
- The Iraqi Union of Accountants and Auditors is an IFAC member organization ([IFAC member profile](https://www.ifac.org/about-ifac/membership/members/iraqi-union-accountants-and-auditors)). This fact does not itself establish University accounting rules.
- KRG publications describe electronic government financial systems. The KRG announcement describes KFMS expenditure monitoring across KRG institutions ([KRG electronic services/system announcement](https://gov.krd/dmi-en/activities/news-and-press-releases/2023/january/in-the-ninth-cabinet-several-major-services-have-been-electronized/)). MoHESR materials describe electronic systems and financial-management support; their publication is evidence of public descriptions, not an SU-IFMS integration specification ([KRG publications archive](https://gov.krd/dmi-en/publications/news-service/), [higher-education publication](https://govkrd.b-cdn.net/Departments/Department%20of%20Media%20and%20Information/English/Publications/News%20Service/Higher%20Education%20in%20the%20Kurdistan%20Region.pdf)).
- KRG Ministry of Planning materials list Public Procurement Regulation No. 2 of 2016 ([regulations index](https://archive.gov.krd/mop/www.mop.gov.krd/index21d0.html?id=394&lng=en&pid=347&sid=1), [2016 regulation PDF](https://archive.gov.krd/mop/www.mop.gov.krd/resources/MoP%20Files/PDF%20Files/companies_classification/english_forms/Public%20Procurement%20Regulation%20No%20%5B2%5D%20of%202016.pdf)). The 2011 regulation is only a historical comparator ([2011 regulation PDF](https://archive.gov.krd/mop/www.mop.gov.krd/resources/MoP%20Files/PDF%20Files/companies_classification/english_forms/Public%20Procurement%20Regulation%20No%20%5B1%5D%20of%202011.pdf)); it is not substituted for the 2016 source.

### Applicability limitations

These public sources do not establish the applicable accounting basis for Soran’s funds, official fiscal-year dates, a University chart of accounts, transaction approval roles, legal application of a particular federal rule, the University’s procurement thresholds, or a system interface specification. IPSAS adoption is not claimed. No public-source fact in this report turns a technical choice into institutional approval.

## Proposed internal-ledger and reporting boundary

1. Keep the SU-IFMS operational ledger distinct from statutory/reporting transformations.
2. Support configurable profiles by legally applicable entity, fund or funding stream. Do not hard-code one basis across all University resources.
3. Preserve mapping capacity for official codes, structures, formats and funding classifications. Do not assert the current internal COA is an official government COA.
4. Label reports as operational management reports until an applicable reporting profile and mapping are approved.
5. Keep the possibility of central-system coexistence: SU-IFMS can support source records and internal controls while remaining mappable to applicable KRG systems. No verified integration API, credential or data format is present in this work. Until one is verified, use controlled export/reconciliation as a future boundary; do not claim integration or replacement of KFMS/MoHESR systems.

## Proposed journal controls implemented in this mission

- Exact decimal debit/credit equality; no floating-point authoritative calculation or tolerance.
- Explicit transaction date and open accounting period.
- Persisted account eligibility checked at create and transition.
- Draft → submitted → approved-and-posted sequence with permission checks, actor/time attribution and idempotent create/correction requests.
- Posted journal entries remain immutable and undeletable through application controls.
- Owner-directed provisional full-correction rule: a new journal linked to the posted original, exact opposite lines, mandatory reason, explicit correction date in an open period, no duplicate full reversal, normal submission/approval/posting controls, and creator/approver separation for the correction.
- Partial correction is a separate adjustment entry concept and is not implemented by this full-reversal path.

The technical implementation is in migration `20261213100000_phase_6_correction_and_period_controls.sql`. This design is not represented as an approved Soran accounting policy. Its operational adoption, role mapping and statutory treatment remain subject to a proper authority decision.

## Proposed period and COA controls

- Period date ranges cannot overlap in the database. The current implementation checks all periods, not only open periods, because the data model has no approved archival/replacement state.
- Open→closed and closed→locked require `accounting.close_period`; closing is denied while draft/submitted journals remain.
- Closed/locked→open requires the new `accounting.reopen_period` permission and mandatory recorded reason. No roles were assigned either permission.
- Period dates remain configurable; no fiscal-year calendar is asserted.
- COA history references are preserved; referenced account deletion is restricted; inactive/non-postable accounts cannot receive new journals; historical lines retain their account relationship.
- No official hierarchy, code system, retirement/reactivation authority or account-history restatement rule is inferred.

## Dimensions, currencies and source evidence

Future designs should distinguish natural account, fund/funding source, project/grant, organization, budget period, transaction currency, counterparty and source-document reference. Budget allocation, reservation, commitment, liability, invoice and cash settlement are distinct concepts. This R1/R2 work does not implement R5/R6.

Financial values remain database `numeric`, with existing two-decimal storage rules. No official currency source, base/reporting currency, FX rate source/date policy or statutory rate treatment is selected. The existing exchange-rate register is not proof of operational FX conversion. No IQD-only assumption is made.

## Procurement and public-system coexistence

Regulation No. 2 of 2016 is an important source for a future requirements mapping; no thresholds, method, exception, committee composition or award authority are inferred here. Existing Phase 5 factual supplier/PO/budget surfaces remain in their narrow safe scope. No procurement lifecycle was implemented in this mission.

## Decision boundary

This report records a technical direction supplied by the project owner and the code implementing that direction. It does not identify an institutional approver, invent a role assignment, or claim institutional policy approval. R10 must evaluate the evidence and any required institutional approvals before production release.
