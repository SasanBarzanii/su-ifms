"""Synthetic response-order and saved-write regressions on the isolated authenticated UI."""
import asyncio
from urllib.parse import parse_qs, urlparse

from playwright.async_api import Error as BrowserError, expect


async def verify_hr_and_requisitions(page, app):
    people = [
        {"id": key, "employee_number": "FIX-" + key.upper(), "full_name": "Fixture " + key.upper(),
         "archived_at": None, "appointment_date": "2020-01-01", "separation_date": None,
         "employment_type": "test", "employment_status": "test"}
        for key in ("a", "b")
    ]
    by_id = {e["id"]: e for e in people}
    histories = {
        "/api/hr/leave-requests": ("requests", {"leave_type": "fixture-leave", "requested_units": 1,
            "measurement_unit": "day", "start_date": "2026-01-01", "end_date": "2026-01-01", "status": "pending"}),
        "/api/hr/professional-records": ("records", {"record_type": "qualification",
            "record_category": "fixture-category", "completed_on": "2026-01-01"}),
        "/api/hr/performance-reviews": ("reviews", {"review_type": "fixture-review", "rating": "fixture-rating",
            "period_start": "2026-01-01", "period_end": "2026-01-31", "status": "pending"}),
        "/api/hr/separations": ("separations", {"separation_type": "fixture-separation",
            "separation_reason": "fixture-reason", "resulting_employment_status": "fixture-status",
            "proposed_separation_date": "2026-01-31", "status": "pending"}),
    }
    keys = ["leave_types", "leave_measurement_units", "qualification_types", "training_types",
            "performance_review_types", "performance_rating_scales", "separation_types", "separation_reasons",
            "employment_statuses", "employment_types", "job_titles", "contract_types", "contract_statuses",
            "organisational_unit_types", "assignment_types", "assignment_reasons"]
    delayed = {}
    writes = []
    approved = False
    fail_refresh = False

    async def hr_route(route):
        nonlocal approved, fail_refresh
        request = route.request
        url = urlparse(request.url)
        q = {k: v[0] for k, v in parse_qs(url.query).items()}
        p = url.path
        try:
            if request.method != "GET":
                writes.append((p, request.post_data_json))
                await route.fulfill(json={"ok": True})
                return
            if p == "/api/hr/employees":
                await route.fulfill(json={"employees": people, "total": 2, "pageSize": 50,
                                           "stats": {"total": 2, "active": 2, "archived": 0}})
            elif p == "/api/hr/employee-picker":
                label = q.get("q", "")
                if label == "slow":
                    delayed.setdefault("picker", asyncio.Event()).set()
                    await asyncio.sleep(1)
                result = people if not label else [e for e in people if label.lower() in e["full_name"].lower()]
                await route.fulfill(json={"employees": result, "selected": by_id.get(q.get("selected")), "has_more": False})
            elif p == "/api/hr/policy-options":
                date = q.get("date", "")
                if date == "2026-01-02":
                    await asyncio.sleep(.7)
                    await route.fulfill(status=503, json={"error": "Synthetic date lookup unavailable"})
                else:
                    suffix = "historical" if date == "2026-01-03" else "current"
                    await route.fulfill(json={"policyOptions": {key: [{"value": key + "-" + suffix}] for key in keys}})
            elif p in histories or p == "/api/hr/leave-balances":
                person = q.get("employee", "a")
                section = q.get("section", "")
                if p == "/api/hr/leave-balances" and section != "adjustments":
                    await route.fulfill(json={section: [], "has_more": {section: False}})
                    return
                if person == "b":
                    delayed.setdefault(p, asyncio.Event()).set()
                    await asyncio.sleep(.9)
                if p in histories:
                    key, fields = histories[p]
                else:
                    key, fields = "adjustments", {"leave_type": "fixture-leave", "measurement_unit": "day",
                        "adjustment_type": "manual_credit", "units": 1, "effective_date": "2026-01-01", "status": "pending"}
                row = dict(fields, id=p.split("/")[-1] + "-" + person, employee_id=person,
                           employee=by_id[person], title="Record " + person.upper(), created_at="2026-01-01")
                await route.fulfill(json={key: [row], "has_more": {section: False} if section else False})
            else:
                await route.fallback()
        except BrowserError:
            # Navigation intentionally abandons some mocked, pending reads.
            if q.get("employee") != "b" and q.get("q") != "slow" and q.get("date") != "2026-01-02":
                raise

    async def requisition_route(route):
        nonlocal approved, fail_refresh
        if route.request.method == "POST":
            writes.append(("requisition", route.request.post_data_json))
            approved = True
            fail_refresh = True
            await route.fulfill(json={"ok": True})
            return
        if fail_refresh:
            fail_refresh = False
            await route.fulfill(status=503, json={"error": "Synthetic register refresh failure"})
            return
        await route.fulfill(json={"rows": [{
            "id": "fixture-requisition", "reference": "FIX-REQ", "category": "fixture", "currency": "IQD",
            "needed_on": "2026-01-01", "justification": "Synthetic", "lines": [], "mine": False,
            "decision": "approved" if approved else None, "policy_version": 1,
        }], "options": {"categories": [], "currencies": [], "units": []}})

    def section(heading):
        return page.get_by_role("heading", name=heading, exact=True).first.locator("xpath=ancestor::section[1]")

    def history(panel, nth=0):
        return panel.get_by_text("Filter history by employee", exact=True).nth(nth).locator("xpath=..")

    await page.route(app + "/api/hr/**", hr_route)
    await page.route(app + "/api/procurement/requisitions**", requisition_route)
    await page.get_by_role("button", name="Human Resources", exact=True).click()
    try:
        # A filter change hides the previous record and its actions while the next
        # query is unresolved. Only the current selected employee returns.
        scenarios = [
            ("Leave administration", 0, "/api/hr/leave-requests", True),
            ("Leave balances & ledger", 1, "/api/hr/leave-balances", True),
            ("Performance Reviews", 0, "/api/hr/performance-reviews", True),
            ("Employee Separation & Exit", 0, "/api/hr/separations", True),
            ("Qualifications & professional development", 0, "/api/hr/professional-records", False),
        ]
        decision_keys = {"/api/hr/leave-requests": "leave_request_id",
                         "/api/hr/leave-balances": "adjustment_id",
                         "/api/hr/performance-reviews": "review_id",
                         "/api/hr/separations": "separation_id"}
        for heading, index, path, has_actions in scenarios:
            write_count = len(writes)
            panel = section(heading)
            picker = history(panel, index).get_by_role("combobox", name="Choose an employee", exact=True)
            if heading == "Leave balances & ledger":
                row = panel.get_by_text("fixture-leave", exact=False)
            else:
                row = panel.locator("article")
            await expect(row.first).to_contain_text("FIX-A")
            await expect(picker).to_be_enabled()
            await picker.select_option("b")
            await asyncio.wait_for(delayed.setdefault(path, asyncio.Event()).wait(), 15)
            # Exclude the picker itself, whose options legitimately retain A.
            await expect(row).to_have_count(0)
            if has_actions:
                await expect(panel.get_by_role("button", name="Approve", exact=True)).to_have_count(0)
            await expect(row.first).to_contain_text("FIX-B")
            if has_actions:
                await expect(panel.get_by_role("button", name="Approve", exact=True)).to_have_count(1)
            assert len(writes) == write_count, "A register filter must not submit a decision."
            if has_actions:
                if path in ("/api/hr/performance-reviews", "/api/hr/separations"):
                    async def confirm(dialog):
                        await dialog.accept("Synthetic test")
                    page.once("dialog", confirm)
                await panel.get_by_role("button", name="Approve", exact=True).click()
                for _ in range(50):
                    if len(writes) > write_count:
                        break
                    await asyncio.sleep(.1)
                assert len(writes) == write_count + 1
                assert writes[-1][1][decision_keys[path]] == path.split("/")[-1] + "-b"
                assert writes[-1][1]["decision"] == "approved"
                # The request is intercepted and no record is persisted.
        print("BROWSER_HR_HISTORY_PASS approval_contexts=4 professional_history=true", flush=True)

        # Search out of order inside the shared employee picker.
        professional = section("Qualifications & professional development")
        h = history(professional)
        search = h.get_by_role("textbox", name="Search by name or employee number")
        picker = h.get_by_role("combobox", name="Choose an employee")
        await search.fill("slow")
        await asyncio.wait_for(delayed.setdefault("picker", asyncio.Event()).wait(), 15)
        await search.fill("fixture a")
        await expect(picker.locator('option[value="a"]')).to_have_count(1)
        await asyncio.sleep(1.1)
        await expect(picker.locator('option[value="a"]')).to_have_count(1)
        await search.fill("no fixture match")
        await expect(picker.locator('option[value="a"]')).to_have_count(0)
        await expect(h.get_by_text("No matching employees", exact=True)).to_be_visible()
        print("BROWSER_HR_PICKER_PASS delayed_search=true", flush=True)

        # A failed effective-date lookup removes old policy choices. A new
        # valid date uses that date's values, never today's values.
        await professional.get_by_role("button", name="Add record", exact=True).click()
        date_scenarios = [
            (professional, "Completion / award date", "Category", "qualification_types"),
            (section("Leave administration"), "Start date", "Leave type", "leave_types"),
            (section("Performance Reviews"), "Period start", "Review type", "performance_review_types"),
            (section("Employee Separation & Exit"), "Proposed separation date", "Separation type", "separation_types"),
        ]
        for i, (panel, date_label, option_label, option_key) in enumerate(date_scenarios):
            if i:
                panel_button = ["New leave request", "New performance review", "New separation request"][i-1]
                await panel.get_by_role("button", name=panel_button, exact=True).click()
            control = panel.get_by_label(option_label, exact=True)
            await panel.get_by_label(date_label, exact=True).fill("2026-01-01")
            await expect(control).to_be_visible()
            try:
                await expect(control.locator(f'option[value="{option_key}-current"]')).to_have_count(1)
            except AssertionError:
                print(f"HR_POLICY_FIXTURE_DIAGNOSTIC key={option_key} options={await control.locator('option').all_text_contents()}", flush=True)
                raise
            await control.select_option(option_key+"-current")
            await panel.get_by_label(date_label, exact=True).fill("2026-01-02")
            await expect(control).to_be_disabled()
            await expect(control.locator(f'option[value="{option_key}-current"]')).to_have_count(0)
            await expect(panel.get_by_text("Unable to load approved options for this date.", exact=False)).to_be_visible()
            await panel.get_by_label(date_label, exact=True).fill("2026-01-03")
            await expect(control.locator(f'option[value="{option_key}-historical"]')).to_have_count(1)
            await expect(control).to_have_value("")
        org = section("Organisational structure & assignments")
        async def exercise_date(form, date_label, option_label, option_key, initial_date=False):
            date_control = form.get_by_label(date_label, exact=True)
            control = form.get_by_label(option_label, exact=True)
            if initial_date:
                await date_control.fill("2026-01-01")
            try:
                await expect(control.locator(f'option[value="{option_key}-current"]')).to_have_count(1)
            except AssertionError:
                print(f"HR_POLICY_FIXTURE_DIAGNOSTIC key={option_key} options={await control.locator('option').all_text_contents()}", flush=True)
                raise
            await control.select_option(option_key+"-current")
            await date_control.fill("2026-01-02")
            await expect(control.locator(f'option[value="{option_key}-current"]')).to_have_count(0)
            await date_control.fill("2026-01-03")
            await expect(control.locator(f'option[value="{option_key}-historical"]')).to_have_count(1)
            await expect(control).to_have_value("")
        await org.get_by_role("button", name="Add unit", exact=True).click()
        await exercise_date(org.locator("form").first, "Effective from", "Unit type", "organisational_unit_types")
        await org.get_by_role("button", name="Cancel", exact=True).click()
        await org.get_by_role("button", name="Record assignment", exact=True).click()
        await exercise_date(org.locator("form").first, "Effective from", "Assignment type", "assignment_types")
        await org.get_by_role("button", name="Cancel", exact=True).click()
        await page.get_by_role("button", name="Add employee", exact=True).click()
        employee_form = page.locator("form").filter(has=page.get_by_label("Appointment date", exact=True))
        await expect(employee_form).to_be_visible()
        await exercise_date(employee_form, "Appointment date", "Employment type", "employment_types", True)
        await page.get_by_role("button", name="Employment contracts", exact=True).click()
        await page.get_by_role("button", name="Add employment contract", exact=True).click()
        contract_form = page.locator("form").filter(has=page.get_by_label("Contract type", exact=True))
        await expect(contract_form).to_be_visible()
        await exercise_date(contract_form, "Start date", "Contract type", "contract_types", True)
        print("BROWSER_HR_POLICY_PASS date_contexts=8 failed_lookup=true selections_reset=true", flush=True)
        await page.get_by_role("button", name="Procurement", exact=True).click()
        panel = section("Purchase requisitions")
        await expect(panel.get_by_text("FIX-REQ", exact=False).first).to_be_visible()
        review = panel.locator("article").filter(has_text="FIX-REQ")
        await review.get_by_label("Decision reference").fill("SYN-APPROVAL")
        await review.get_by_role("button", name="Approve", exact=True).click()
        await expect(panel.get_by_text("Requisition action saved.", exact=True)).to_be_visible()
        await expect(panel.get_by_text("The register could not be refreshed.", exact=False)).to_be_visible()
        await expect(panel.get_by_role("button", name="Approve", exact=True)).to_have_count(0)
        await panel.get_by_role("button", name="Reload requisitions").click()
        await expect(review.get_by_text("FIX-REQ · Approved", exact=True)).to_be_visible()
        assert len(writes) == 5 and writes[-1][0] == "requisition"
        print("BROWSER_REQUISITION_PASS acknowledged_write_refresh_failure=true retry_read_only=true", flush=True)
    finally:
        await page.unroute(app + "/api/hr/**", hr_route)
        await page.unroute(app + "/api/procurement/requisitions**", requisition_route)
