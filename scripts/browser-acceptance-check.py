"""Browser regression against the authenticated, disposable CI application.

Deliberately delayed/failed register requests and the synthetic AI model
response in these scenarios are intercepted. Real sign-in, access control, shell navigation and UI
rendering use the same isolated Supabase and Next.js stack as HTTP acceptance.
No external URLs, live deployment, or real credentials are accepted.
"""
import asyncio
import json
import os
import re
import sys
from urllib.parse import parse_qs, urlparse

from playwright.async_api import Error as BrowserError, async_playwright, expect
from hr_context_browser_check import verify_hr_and_requisitions
from accounting_precision_parent_browser_check import verify_accounting_precision_and_parent_search, verify_payroll_run_context

expect.set_options(timeout=45_000)


def local_origin(value):
    parsed = urlparse(value)
    return parsed.scheme == "http" and parsed.hostname in ("127.0.0.1", "localhost") and not parsed.username and not parsed.password


def meta(page=1):
    return {"page": page, "page_size": 50, "total": 1, "has_more": False}


def budget(year):
    return {
        "id": f"allocation-{year}", "financial_year": int(year),
        "account_id": f"account-{year}", "account_code": f"AC-{year}",
        "account_name": f"Synthetic {year}", "planned_amount": "123.45",
    }


def student(label):
    return {
        "id": f"student-{label}", "student_number": f"ST-{label}",
        "full_name": f"Synthetic {label}", "full_name_ku": None,
        "full_name_ar": None, "email": None, "phone": None,
        "admission_date": "2026-01-01", "archived_at": None,
        "student_enrollments": [],
    }


def rate(label):
    return {
        "id": f"FX-{label}", "currency_code": "USD", "target_currency_code": "IQD",
        "rate_to_iqd": "1500", "conversion_rate": "1500", "rate_type": "TEST",
        "source": f"Synthetic {label}", "effective_date": "2026-01-01",
        "created_by": "fixture", "created_at": "2026-01-01T00:00:00Z",
    }


async def run():
    if os.environ.get("GITHUB_ACTIONS") != "true" or os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
        raise RuntimeError("Dedicated GitHub-hosted runner only.")
    config = json.load(sys.stdin)
    app, api = config["app"], config["api"]
    if app != "http://127.0.0.1:3137" or not local_origin(api) or not config["email"].endswith("@example.com"):
        raise RuntimeError("Only isolated acceptance fixture origins and accounts are allowed.")

    async with async_playwright() as p:
        executable = os.environ.get("SU_IFMS_BROWSER_EXECUTABLE")
        browser = await p.chromium.launch(**({"executable_path": executable} if executable else {}))
        print("BROWSER_RUNTIME_PASS", flush=True)
        context = await browser.new_context(viewport={"width": 1366, "height": 850}, locale="en-US")
        page = await context.new_page()
        page.set_default_timeout(45_000)
        writes = []
        ai_requests = []
        ai_status_requests = []
        delayed = {key: asyncio.Event() for key in ("budget", "student", "rate")}
        route_errors = []

        async def intercept(route):
            req = route.request
            parsed = urlparse(req.url)
            query = {key: values[0] for key, values in parse_qs(parsed.query).items()}
            is_delayed = False
            try:
                if parsed.path == "/api/ai-sib" and req.method == "GET":
                    ai_status_requests.append(True)
                    if len(ai_status_requests) == 1:
                        await route.fulfill(status=503, json={"error": "unavailable"})
                    else:
                        await route.continue_()
                elif parsed.path == "/api/ai-sib" and req.method == "POST":
                    # Never send the synthetic model question outside the test.
                    body = req.post_data_json
                    ai_requests.append(body)
                    if len(ai_requests) == 3:
                        await route.abort("failed")
                    elif len(ai_requests) > 1:
                        await route.fulfill(status=429, json={"error": "quota"})
                    else:
                        status = await page.request.get(app + "/api/ai-sib")
                        actor = (await status.json())["actorId"]
                        await route.fulfill(json={"success": True, "answer": "Synthetic fixture: review the effective HR policy before proceeding.", "actorId": actor,
                            "requestId": "synthetic-ai-request", "model": "openai/gpt-oss-120b", "effectiveDate": body["effectiveDate"], "modules":["hr"], "journalProposal": None,
                            "sources": [{"module": "hr", "policyAvailability": "available", "policies": [{"key": "hr.options", "state": "not_configured"}], "facts": []}]})
                elif parsed.path == "/api/budget/accounts":
                    await route.fulfill(json={"accounts": [{
                        "account_id": "account-2026", "account_code": "AC-2026",
                        "account_name": "Synthetic", "account_type": "expense",
                    }], "pagination": meta()})
                elif parsed.path == "/api/budget/planned":
                    year = query.get("financial_year", "2026")
                    if year == "2024":
                        is_delayed = True
                        delayed["budget"].set()
                        await asyncio.sleep(1)
                    if year == "2025":
                        await route.fulfill(status=503, json={"error": "Synthetic fixture failure"})
                    else:
                        await route.fulfill(json={"planned_budget_lines": [budget(year)], "pagination": meta(int(query.get("page", "1")))})
                elif parsed.path == "/api/budget/lines":
                    assert req.method == "PATCH"
                    writes.append(req.post_data_json)
                    await route.abort("failed")
                elif parsed.path == "/api/student-finance/students" and req.method == "GET":
                    label = query.get("q", "base")
                    if label == "slow":
                        is_delayed = True
                        delayed["student"].set()
                        await asyncio.sleep(1)
                    if label == "fail":
                        await route.fulfill(status=503, json={"error": "Synthetic fixture failure"})
                    else:
                        await route.fulfill(json={"students": [student(label)], "count": 1, "page": int(query.get("page", "1"))})
                elif parsed.path == "/api/exchange-rates" and req.method == "GET":
                    label = query.get("q", "base")
                    if label == "slow":
                        is_delayed = True
                        delayed["rate"].set()
                        await asyncio.sleep(1)
                    if label == "fail":
                        await route.fulfill(status=503, json={"error": "Synthetic fixture failure"})
                    else:
                        await route.fulfill(json={
                            "currencies": [{"currency_code": "USD", "currency_name": "Dollar"},
                                           {"currency_code": "IQD", "currency_name": "Dinar"}],
                            "exchange_rates": [rate(label)], "pagination": meta(int(query.get("page", "1"))),
                        })
                else:
                    await route.continue_()
            except BrowserError:
                # A newer filter intentionally aborts the delayed former request.
                if not is_delayed:
                    route_errors.append(parsed.path)

        try:
            await page.route(app + "/api/**", intercept)
            await page.goto(app + "/login")
            await expect(page.locator("#email")).to_be_visible()
            # Test the real login page and the SDK's response handling. Only the
            # synthetic temporary outage is intercepted; success uses real Auth.
            auth_pattern = re.compile(re.escape(api.rstrip("/")) + r"/auth/v1/token(?:\?.*)?$")

            async def outage(route):
                if route.request.method == "OPTIONS":
                    await route.fulfill(status=204, headers={
                        "access-control-allow-origin": "*",
                        "access-control-allow-headers": "*",
                        "access-control-allow-methods": "POST, OPTIONS",
                    })
                    return
                await route.fulfill(status=503, json={"code": "unexpected_failure", "message": "Synthetic service outage"},
                                    headers={"access-control-allow-origin": "*"})

            await page.locator("#email").fill(config["email"])
            await page.locator("#password").fill("synthetic-wrong-password")
            await page.get_by_role("button", name="Sign in securely").click()
            await expect(page.locator("form").get_by_role("alert")).to_contain_text("Invalid email or password")
            await page.route(auth_pattern, outage)
            await page.locator("#password").fill(config["password"])
            await page.get_by_role("button", name="Sign in securely").click()
            await expect(page.locator("form").get_by_role("alert")).to_contain_text("temporarily unavailable")
            await page.unroute(auth_pattern, outage)
            await page.get_by_role("button", name="Sign in securely").click()
            await expect(page.get_by_role("button", name="Budgets & Assets", exact=True)).to_be_visible(timeout=90_000)
            print("BROWSER_LOGIN_PASS credential_denial=true outage_feedback=true real_login=true", flush=True)

            # A transient capability failure is not the same as explicit disablement.
            retry_ai = page.get_by_role("button", name="Retry AI-S.I.B", exact=True)
            await expect(retry_ai).to_be_visible()
            await expect(page.get_by_role("button", name="AI-S.I.B", exact=True)).to_have_count(0)
            await retry_ai.click()
            await expect(page.get_by_role("button", name="AI-S.I.B", exact=True)).to_be_visible()
            assert len(ai_status_requests) >= 2

            # AI-S.I.B is an ordinary authenticated module, with automatic context.
            await page.get_by_role("button", name="AI-S.I.B", exact=True).click()
            chat = page.locator('section[aria-label="AI-S.I.B"]')
            await expect(chat).to_be_visible()
            await expect(chat.get_by_text("How can I help?", exact=True)).to_be_visible()
            await expect(chat.get_by_label("Human Resources", exact=True)).to_have_count(0)
            await chat.get_by_label("Your question", exact=True).fill("Which policy is required for this fictional employee?")
            send = chat.get_by_role("button", name="Ask AI-S.I.B", exact=True)
            await expect(send).to_be_disabled()
            await chat.get_by_label(re.compile("I understand that authorized context")).check()
            await send.click()
            await expect(chat.get_by_text("Synthetic fixture: review the effective HR policy before proceeding.", exact=True)).to_be_visible()
            assert ai_requests[0]["autoRoute"] is True and "modules" not in ai_requests[0] and ai_requests[0]["dataAcknowledgement"] is True
            await chat.get_by_label("Your question", exact=True).fill("Another fictional question")
            await send.click()
            await expect(chat.get_by_role("alert")).to_be_visible()
            await expect(chat.get_by_text("Which policy is required for this fictional employee?", exact=True)).to_be_visible()
            # A genuine intercepted browser transport failure must be rendered as
            # the selected language, including after an existing alert changes language.
            await chat.get_by_label("Your question", exact=True).fill("Fictional network failure")
            await send.click()
            await expect(chat.get_by_text("The AI service or authorized context is temporarily unavailable. No transaction was changed.", exact=True)).to_be_visible()
            for language, unavailable in (
                ("کوردی", "خزمەتگوزاری یان زانیاریی مۆڵەتپێدراو کاتییانە بەردەست نییە."),
                ("العربية", "خدمة الذكاء الاصطناعي أو السياق المصرح به غير متاح مؤقتاً."),
            ):
                await page.get_by_role("button", name=language, exact=True).click()
                await expect(chat.get_by_text(unavailable, exact=True)).to_be_visible()
                await expect(chat.get_by_text("Failed to fetch", exact=True)).to_have_count(0)
            await page.get_by_role("button", name="English", exact=True).click()
            print("BROWSER_AI_RECOVERY_PASS capability_retry=true localized_network_failure=true", flush=True)
            await page.get_by_role("button", name="Human Resources", exact=True).click()
            await expect(chat).to_be_hidden()
            await page.get_by_role("button", name="AI-S.I.B", exact=True).click()
            await expect(chat.get_by_text("Which policy is required for this fictional employee?", exact=True)).to_be_visible()
            print("BROWSER_AI_SIB_PASS real_role_gate=true dedicated_module=true automatic_context_protocol=true conversation_history=true synthetic_model_response=true quota_message=true", flush=True)

            # B01/B02/B03: open the actual Budget module, not a test-only route.
            await page.get_by_role("button", name="Budgets & Assets", exact=True).click()
            await expect(page.get_by_text("AC-2026 · Synthetic 2026", exact=True)).to_be_visible()
            year = page.locator('input[name="financial_year"]')
            action = page.get_by_role("button", name="Filter planned rows", exact=True)
            await year.fill("2025")
            await action.click()
            await expect(page.get_by_text("Unable to load budget allocations.", exact=True)).to_be_visible()
            await expect(page.get_by_role("button", name="Edit amount", exact=True)).to_have_count(0)
            await year.fill("2024")
            await action.click()
            await asyncio.wait_for(delayed["budget"].wait(), 20)
            await year.fill("2027")
            await action.click()
            await expect(page.get_by_text("AC-2027 · Synthetic 2027", exact=True)).to_be_visible()
            await asyncio.sleep(1.1)
            await expect(page.get_by_text("AC-2024 · Synthetic 2024", exact=True)).to_have_count(0)
            await page.get_by_role("button", name="Edit amount", exact=True).click()
            await page.get_by_label("Planned amount for AC-2027", exact=True).fill("456.78")
            await page.get_by_role("button", name="Save", exact=True).click()
            await expect(page.get_by_text("Unable to confirm allocation update. Refresh the register before trying again.", exact=True)).to_be_visible()
            assert writes == [{"id": "allocation-2027", "planned_amount": "456.78"}], "Budget targeted a wrong allocation or retried an uncertain write."
            await expect(page.get_by_role("button", name="Edit amount", exact=True)).to_have_count(0)
            print("BROWSER_BUDGET_PASS delayed_year=true failed_search=true interrupted_write=true", flush=True)

            # B04: real accessible labels in both RTL languages.
            await year.fill("2026")
            await action.click()
            await expect(page.get_by_text("AC-2026 · Synthetic 2026", exact=True)).to_be_visible()
            row = page.locator("tr").filter(has_text="AC-2026")
            await row.get_by_role("button", name="Edit amount", exact=True).click()
            for language, label in (("کوردی", "بڕی پلاندانراو بۆ AC-2026"), ("العربية", "المبلغ المخطط للحساب AC-2026")):
                await page.get_by_role("button", name=language, exact=True).click()
                await expect(page.locator("html")).to_have_attribute("dir", "rtl")
                await expect(row.locator("input")).to_have_attribute("aria-label", label)
            await page.get_by_role("button", name="English", exact=True).click()
            await expect(page.locator("html")).to_have_attribute("dir", "ltr")
            print("BROWSER_BUDGET_LOCALIZATION_PASS ku=true ar=true", flush=True)

            # S01: action eligibility from prior student search is removed.
            await page.get_by_role("button", name="Student Finance", exact=True).click()
            await expect(page.get_by_text("ST-base", exact=True)).to_be_visible()
            await page.get_by_role("button", name="Edit student", exact=True).click()
            search = page.get_by_label("Search student number or name")
            await search.fill("fail")
            await expect(page.get_by_role("button", name="Retry student register", exact=True)).to_be_visible()
            await expect(page.get_by_text("ST-base", exact=True)).to_have_count(0)
            await expect(page.get_by_role("button", name="Archive", exact=True)).to_have_count(0)
            await expect(page.get_by_role("button", name="Update student", exact=True)).to_have_count(0)
            await search.fill("slow")
            await asyncio.wait_for(delayed["student"].wait(), 20)
            await search.fill("fresh")
            await expect(page.get_by_text("ST-fresh", exact=True)).to_be_visible()
            await asyncio.sleep(1.1)
            await expect(page.get_by_text("ST-slow", exact=True)).to_have_count(0)
            print("BROWSER_STUDENT_PASS stale_actions_removed=true delayed_search=true", flush=True)

            # F01: a failed and delayed exchange-rate query in the real shell.
            summary = page.get_by_text("Exchange-rate administration", exact=True)
            await summary.click()
            await expect(page.get_by_text("FX-base", exact=True)).to_be_visible()
            search = page.get_by_label("Search exchange-rate records", exact=True)
            await search.fill("fail")
            await expect(page.get_by_text("Unable to load exchange-rate records.", exact=True)).to_be_visible()
            await expect(page.get_by_text("FX-base", exact=True)).to_have_count(0)
            await search.fill("slow")
            await asyncio.wait_for(delayed["rate"].wait(), 20)
            await search.fill("fresh")
            await expect(page.get_by_text("FX-fresh", exact=True)).to_be_visible()
            await asyncio.sleep(1.1)
            await expect(page.get_by_text("FX-slow", exact=True)).to_have_count(0)
            assert not route_errors, "Unexpected browser fixture route errors."
            print("BROWSER_EXCHANGE_PASS failed_search=true delayed_search=true", flush=True)

            await verify_hr_and_requisitions(page, app)
            await verify_accounting_precision_and_parent_search(page, app)
            await verify_payroll_run_context(page, app)

            # UAT-01: repeat a real password sign-in after normal sign-out.
            # The second tab shares the isolated test session; no real user or
            # production account is touched. Close it before starting a new session.
            second = await context.new_page()
            await second.goto(app + "/")
            await expect(second.get_by_role("button", name="Budgets & Assets", exact=True)).to_be_visible(timeout=90_000)
            await page.get_by_role("button", name="Sign out", exact=True).click()
            await expect(page.locator("#email")).to_be_visible(timeout=30_000)
            await second.reload()
            await expect(second.locator("#email")).to_be_visible(timeout=30_000)
            await second.close()
            # Switch directly from the signed-out administrator to a fresh
            # restricted fixture account, without a redundant password sign-in.
            await expect(page.locator("#email")).to_be_visible(timeout=30_000)
            await page.locator("#email").fill(config["limitedEmail"])
            await page.locator("#password").fill(config["password"])
            async with page.expect_response(lambda response: auth_pattern.match(response.url) is not None and response.request.method == "POST") as sign_in:
                await page.get_by_role("button", name="Sign in securely").click()
            auth_result=await sign_in.value
            if not auth_result.ok:
                body=await auth_result.json()
                code=body.get("code","unknown")
                raise AssertionError("Limited fixture password authentication returned "+str(auth_result.status)+" ("+str(code)[:60]+")")
            try:
                await expect(page).to_have_url(app + "/", timeout=45_000)
                await expect(page.get_by_role("button", name="Human Resources", exact=True)).to_be_visible(timeout=90_000)
                await expect(page.get_by_role("button", name="AI-S.I.B", exact=True)).to_be_visible(timeout=90_000)
            except AssertionError:
                messages=await page.locator("form").get_by_role("alert").all_text_contents()
                raise AssertionError("Limited fixture account switch did not establish authorized workspace; "+("login feedback: "+messages[0] if messages else "no visible login feedback"))
            await page.get_by_role("button", name="AI-S.I.B", exact=True).click()
            await expect(chat.get_by_text("How can I help?", exact=True)).to_be_visible()
            await expect(chat.get_by_text("Which policy is required for this fictional employee?", exact=True)).to_have_count(0)
            await expect(page.get_by_role("button", name="Payroll", exact=True)).to_have_count(0)
            print("BROWSER_SESSION_RECOVERY_PASS signed_out=true old_tab_redirected=true real_relogin=true", flush=True)
            print("BROWSER_AI_ACCOUNT_SWITCH_PASS separate_accounts=true no_previous_chat=true restricted_navigation=true", flush=True)
        finally:
            await context.close()
            await browser.close()


if __name__ == "__main__":
    # Suppress credential-bearing debug request bodies and browser traces.
    try:
        asyncio.run(run())
    except Exception as error:
        print("ERROR: Browser acceptance failed:", type(error).__name__, re.sub(r"[a-f0-9]{56}", "[synthetic credential]", str(error)).replace("\n", " ")[:400], file=sys.stderr)
        sys.exit(1)
