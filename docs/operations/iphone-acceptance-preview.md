# Private iPhone acceptance preview

This launcher is only on the acceptance branch. Use a **new, separate GitHub Codespace** using the repository's acceptance branch. Do not update or reuse the original operating Codespace. Select the smallest supported machine and confirm available included usage before starting it. The forwarded app port must stay **Private**. Do not share a forwarded port publicly or use production keys.

1. In GitHub, enable a Codespaces user secret named `SU_IFMS_UAT_PUBLISHABLE_KEY` for this repository only. Its value is the **publishable** key from the owner-designated development project. The admin credentials, database password and service-role key are neither used nor required.
2. Create a new Codespace from `dev/owner-acceptance-preview` and give it a distinctive test-only name. After initialization, open port **3000** from **Ports**. The preview will use the verified development project only. Stop the Codespace when not testing.
3. Sign in with the owner acceptance account. Use **Financial Reports** for October 1–31, 2026 (as-of reports: October 31). The sample Balance Sheet shows cash of **1,100.08 IQD**; the sample income and expense are **1,000.15** and **0.07 IQD**. In **Settings & Users → Institutional configuration → Financial report setup**, review the separately prepared Balance Sheet draft. Your account can approve that draft, but your own new drafts still require independent approval.
4. The sample records are marked **TEST ONLY**. October data and the narrow Other Income mapping are for rehearsing the system; they are not official University settings. Do not enter or upload actual salary, employee, student, bank or other institutional data in this rehearsal.

The account is for testing only. Do not share its password or copy the role, sample policy, report versions, or journals into a future production environment.
