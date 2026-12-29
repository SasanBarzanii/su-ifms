"""Read-only UI regression using synthetic intercepted accounting responses.

Called by the authenticated disposable CI browser suite. No journal or account
mutation is sent to the backend, and no live deployment is used.
"""
import asyncio
import re
from urllib.parse import parse_qs, urlparse

from playwright.async_api import Error as BrowserError, expect


async def verify_accounting_precision_and_parent_search(page, app):
    account_id = "11111111-1111-4111-8111-111111111111"
    parent_id = "55555555-5555-4555-8555-555555555555"
    new_parent_id = "66666666-6666-4666-8666-666666666666"
    second_parent_id = "77777777-7777-4777-8777-777777777777"
    writes = []
    parent_queries = []
    slow_requested = asyncio.Event()

    def account(identifier, code, label, parent=None):
        return {
            "id": identifier, "account_code": code, "account_name": label,
            "account_name_ku": None, "account_name_ar": None, "account_type": "asset",
            "normal_balance": "debit", "is_postable": parent is not None,
            "is_active": True, "parent_id": parent["id"] if parent else None,
            "parent": parent, "description": None, "created_at": "2026-01-01T00:00:00Z",
            "updated_at": "2026-01-01T00:00:00Z",
        }

    parent = account(parent_id, "P-5500", "Current parent outside page one")
    new_parent = account(new_parent_id, "P-5600", "Replacement parent found by search")
    second_parent = account(second_parent_id, "P-0101", "Second page parent")
    initial_parent = account("88888888-8888-4888-8888-888888888888", "P-0001", "First page parent")
    child = account(account_id, "CH-01", "Fixture child account", parent)

    pattern = re.compile(re.escape(app) + r"/api/(?:chart-of-accounts|accounting/journal-entry-options|accounting/journal-entries)(?:\?.*)?$")

    async def intercept(route):
        request = route.request
        parsed = urlparse(request.url)
        q = {k: vals[0] for k, vals in parse_qs(parsed.query).items()}
        slow = False
        try:
            if parsed.path == "/api/accounting/journal-entry-options":
                await route.fulfill(json={"accounts": [child], "periods": []})
            elif parsed.path == "/api/accounting/journal-entries":
                assert request.method == "POST"
                writes.append(request.post_data_json)
                await route.fulfill(json={"success": True, "journal_entry_id": account_id})
            elif parsed.path == "/api/chart-of-accounts":
                assert request.method == "GET", "Chart fixture must not mutate any account."
                scope = q.get("scope")
                if scope == "summary":
                    await route.fulfill(json={"summary": {"active": 5600, "inactive": 0, "postable": 1}})
                elif scope == "parents":
                    parent_queries.append(q)
                    assert q.get("type") == "asset" and q.get("page_size") == "100"
                    assert q.get("exclude_id") == account_id
                    term = q.get("q", "")
                    if term == "slow":
                        slow = True
                        slow_requested.set()
                        await asyncio.sleep(.9)
                    if term == "fail":
                        await route.fulfill(status=503, json={"error": "Synthetic parent lookup failed"})
                    elif term == "Replacement":
                        await route.fulfill(json={"accounts": [new_parent], "count": 1, "hasMore": False})
                    else:
                        result = [second_parent] if q.get("page") == "2" else [initial_parent]
                        await route.fulfill(json={"accounts": result, "count": 5599, "hasMore": True})
                else:
                    await route.fulfill(json={"success": True, "count": 1, "hasMore": False, "accounts": [child]})
        except BrowserError:
            if not slow:
                raise

    await page.route(pattern, intercept)
    try:
        await page.goto(app + "/journal-entries/new")
        await expect(page.get_by_role("button", name="Save as Draft", exact=True)).to_be_visible()
        await page.get_by_label("Description *", exact=True).fill("Synthetic precision regression")
        for _ in range(2):
            await page.get_by_role("button", name="+ Add Line", exact=True).click()
        pickers = page.locator("form select").filter(has=page.locator('option[value="' + account_id + '"]'))
        await expect(pickers).to_have_count(4)
        for picker in await pickers.all():
            await picker.select_option(account_id)
        amounts = page.locator('input[inputmode="decimal"]')
        await expect(amounts).to_have_count(8)
        values = ("9706433954845.56", "9589151670551.32", "7424094318592.92")
        for index, value in enumerate(values):
            await amounts.nth(index * 2).fill(value)
        await amounts.nth(7).fill("26719679943989.81")
        await expect(page.get_by_role("button", name="Save as Draft", exact=True)).to_be_disabled()
        await amounts.nth(7).fill("26719679943989.80")
        await expect(page.get_by_text("26,719,679,943,989.80", exact=True)).to_have_count(2)
        await expect(page.get_by_text("✓ Journal entry is balanced.", exact=True)).to_be_visible()
        await expect(page.get_by_role("button", name="Save as Draft", exact=True)).to_be_enabled()
        await page.get_by_role("button", name="Save as Draft", exact=True).click()
        await expect(page.get_by_text("Draft saved successfully. Journal ID:", exact=False)).to_be_visible()
        assert len(writes) == 1
        assert [(line["debit"], line["credit"]) for line in writes[0]["lines"]] == [
            (value, "0.00") for value in values
        ] + [("0.00", "26719679943989.80")]

        # Exercise actual language controls and ensure the journal success copy
        # resolves through the UI dictionary in Sorani and Arabic.
        for language, confirmation in [
            ("کوردی", "✓ تۆمارەکە هاوسەنگە."),
            ("العربية", "✓ قيد اليومية متوازن."),
        ]:
            await page.goto(app + "/")
            await page.get_by_role("button", name=language, exact=True).click()
            await page.goto(app + "/journal-entries/new")
            amounts = page.locator('input[inputmode="decimal"]')
            await expect(amounts).to_have_count(4)
            await amounts.nth(0).fill("10.25")
            await amounts.nth(3).fill("10.25")
            await expect(page.get_by_text(confirmation, exact=True)).to_be_visible()
            await expect(page.get_by_text("✓ Journal entry is balanced.", exact=True)).to_have_count(0)
        await page.goto(app + "/")
        await page.get_by_role("button", name="English", exact=True).click()

        await page.goto(app + "/chart-of-accounts")
        await expect(page.get_by_text("Fixture child account", exact=True)).to_be_visible()
        assert parent_queries == [], "Account register must not preload thousands of parents."
        await expect(page.get_by_text("P-5500 — Current parent outside page one", exact=True)).to_be_visible()
        await page.get_by_role("button", name="Edit", exact=True).click()
        form = page.locator("form")
        selector = form.locator('select[name="parent_id"]')
        search = form.locator('input[name="parent_search"]')
        await expect(selector).to_be_enabled()
        await expect(selector).to_have_value(parent_id)
        await form.get_by_role("button", name="Next", exact=True).click()
        await expect(selector.locator('option[value="' + second_parent_id + '"]')).to_have_count(1)
        await expect(selector).to_have_value(parent_id)
        await search.fill("fail")
        await expect(form.get_by_text("Unable to load parent accounts.", exact=True)).to_be_visible()
        await expect(selector).to_be_disabled()
        await expect(selector).to_have_value(parent_id)
        await search.fill("slow")
        await asyncio.wait_for(slow_requested.wait(), 20)
        await search.fill("Replacement")
        await expect(selector.locator('option[value="' + new_parent_id + '"]')).to_have_count(1)
        await selector.select_option(new_parent_id)
        await asyncio.sleep(1)
        await expect(selector).to_have_value(new_parent_id)
        await expect(selector.locator('option[value="' + initial_parent["id"] + '"]')).to_have_count(0)
        await form.get_by_role("button", name="Cancel", exact=True).click()
        assert any(query.get("q") == "Replacement" and query.get("page") == "1" for query in parent_queries)
        print("BROWSER_ACCOUNTING_PRECISION_PARENT_PASS exact_large_amounts=true balanced_copy_rtl=true paginated_parents=true selected_parent_retained=true stale_search_ignored=true", flush=True)
    finally:
        await page.unroute(pattern, intercept)
        await page.goto(app + "/")


async def verify_payroll_run_context(page, app):
    """Run-specific unsaved fields never migrate to another run."""
    unit = "55555555-1111-4111-8111-111111111111"
    period = "55555555-2222-4222-8222-222222222222"
    drafts = ("55555555-3333-4333-8333-333333333333", "55555555-4444-4444-8444-444444444444")
    finalized = ("55555555-5555-4555-8555-555555555555", "55555555-6666-4666-8666-666666666666")
    journal_event = "55555555-7777-4777-8777-777777777777"
    writes = []
    pending = asyncio.Event()
    allow_response = asyncio.Event()
    runs = [{"id": identifier, "status": state, "currency_code": "IQD", "kind": "regular", "created_at": "2026-12-23"}
            for state, identifiers in [("draft", drafts), ("finalized", finalized)] for identifier in identifiers]
    pattern = re.compile(re.escape(app) + r"/api/payroll(?:/finance)?(?:\?.*)?$")

    async def intercept(route):
        request = route.request
        parsed = urlparse(request.url)
        q = {k: vals[0] for k, vals in parse_qs(parsed.query).items()}
        if request.method == "POST":
            writes.append((parsed.path, request.post_data_json))
            pending.set()
            await asyncio.wait_for(allow_response.wait(), 20)
            await route.fulfill(json={"success": True})
        elif parsed.path == "/api/payroll/finance":
            await route.fulfill(json={"finance": {"can_generate": True, "events": [
                {"id": journal_event, "kind": "payroll_accrual", "status": "pending",
                 "event_date": "2026-12-23", "amount": "1.00", "currency": "IQD"}
            ], "budget": []}})
        else:
            result = {"units": [{"id": unit, "name": "Synthetic payroll unit", "can_read": True}]}
            if q.get("unit") == unit:
                result.update({
                    "periods": [{"id": period, "name": "Synthetic December", "status": "open",
                                 "starts_on": "2026-12-01", "ends_on": "2026-12-31"}],
                    "runs": runs, "actor": "synthetic-other-actor", "payments": [],
                    "employees": [{"id": journal_event, "name": "Synthetic Employee"}],
                    "currencies": [{"code": "IQD", "name": "Iraqi dinar"}],
                })
            await route.fulfill(json=result)

    await page.route(pattern, intercept)
    try:
        await page.goto(app + "/")
        await page.get_by_role("button", name="Payroll", exact=True).click()
        payroll = page.locator('section[aria-label="Payroll"]')
        await payroll.locator('select[name="payroll-unit"]').select_option(unit)
        await payroll.locator('select[name="payroll-period"]').select_option(period)
        await payroll.get_by_role("button", name="Payroll runs", exact=True).click()
        run = payroll.locator('select[name="payroll-run"]')
        await run.select_option(drafts[0])
        add_input = payroll.locator("details").filter(has=page.get_by_text("Add input for review", exact=True)).first
        await add_input.locator("summary").click()
        await add_input.locator('input[name="amount"]').fill("1.25")
        await add_input.locator('input[name="reference"]').fill("synthetic-stale-input")
        await run.select_option(drafts[1])
        await expect(add_input.locator("summary")).to_be_visible()
        if not await add_input.locator('input[name="reference"]').is_visible():
            await add_input.locator("summary").click()
        await expect(add_input.locator('input[name="amount"]')).to_have_value("")
        await expect(add_input.locator('input[name="reference"]')).to_have_value("")

        await payroll.get_by_role("button", name="Calculate payroll", exact=True).click()
        await asyncio.wait_for(pending.wait(), 20)
        await expect(run).to_be_disabled()
        await expect(payroll.locator('select[name="payroll-period"]')).to_be_disabled()
        assert writes[-1][1]["payload"]["run_id"] == drafts[1]
        allow_response.set()
        await expect(run).to_be_enabled()

        await payroll.get_by_role("button", name="Payments and reconciliation", exact=True).click()
        await run.select_option(finalized[0])
        await payroll.locator('input[name="reference"]').fill("synthetic-stale-payment")
        await run.select_option(finalized[1])
        await expect(payroll.locator('input[name="reference"]')).to_have_value("")
        await expect(payroll.get_by_role("button", name="Generate journal draft", exact=True)).to_be_visible()
        pending.clear()
        allow_response.clear()
        await payroll.get_by_role("button", name="Generate journal draft", exact=True).click()
        await asyncio.wait_for(pending.wait(), 20)
        await expect(run).to_be_disabled()
        await expect(payroll.get_by_role("button", name="Prepare payment", exact=True)).to_be_disabled()
        await expect(payroll.get_by_role("button", name="Payroll runs", exact=True)).to_be_disabled()
        assert writes[-1] == ("/api/payroll/finance", {"eventId": journal_event})
        allow_response.set()
        await expect(run).to_be_enabled()
        print("BROWSER_PAYROLL_RUN_CONTEXT_PASS input_form_reset=true payment_reference_reset=true processing_run_locked=true finance_run_locked=true", flush=True)
    finally:
        allow_response.set()
        await page.unroute(pattern, intercept)
        await page.goto(app + "/")
