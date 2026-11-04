#!/usr/bin/env python3
"""Human-like Google search in the user's real Firefox via Selenium.

Usage:
  python search.py "query" [--max-results N] [--lang de|en] [--headless]
                          [--output results.json] [--scroll] [--screenshot out.png]
"""
import argparse
import json
import random
import sys
import time
from pathlib import Path

from selenium import webdriver
from selenium.webdriver.common.by import By
from selenium.webdriver.common.keys import Keys
from selenium.webdriver.common.action_chains import ActionChains
from selenium.webdriver.firefox.options import Options
from selenium.webdriver.support.ui import WebDriverWait
from selenium.webdriver.support import expected_conditions as EC

FIREFOX_BINARY = r"C:\Program Files\Mozilla Firefox\firefox.exe"
PROFILE_DIR = r"C:\Users\admin\AppData\Local\human-google-search\firefox-profile"
GOOGLE_HOME = {
    "de": "https://www.google.de/",
    "en": "https://www.google.com/",
}


def human_type(element, text, min_delay=0.04, max_delay=0.16):
    for ch in text:
        element.send_keys(ch)
        time.sleep(random.uniform(min_delay, max_delay))
        # occasional thinking pause
        if random.random() < 0.08:
            time.sleep(random.uniform(0.2, 0.5))


def accept_cookies(driver, timeout=6):
    candidates = [
        "//button[.//div[contains(text(),'Alle akzeptieren')]]",
        "//button[contains(.,'Alle akzeptieren')]",
        "//button[contains(.,'Accept all')]",
        "//button[contains(.,'I agree')]",
        "//button[@aria-label='Alle akzeptieren']",
        "//button[@aria-label='Accept all']",
    ]
    for xp in candidates:
        try:
            btn = WebDriverWait(driver, timeout).until(
                EC.element_to_be_clickable((By.XPATH, xp))
            )
            btn.click()
            time.sleep(random.uniform(0.6, 1.2))
            return True
        except Exception:
            continue
    return False


def build_driver(headless=False):
    import os
    os.makedirs(PROFILE_DIR, exist_ok=True)
    from selenium.webdriver.firefox.firefox_profile import FirefoxProfile
    import os
    os.makedirs(PROFILE_DIR, exist_ok=True)
    profile = FirefoxProfile(PROFILE_DIR)
    opts = Options()
    opts.binary_location = FIREFOX_BINARY
    opts.profile = profile
    # make automation less obvious
    try:
        opts.set_preference("dom.webdriver.enabled", False)
        opts.set_preference("useAutomationExtension", False)
    except Exception:
        pass
    if headless:
        opts.add_argument("-headless")
    driver = webdriver.Firefox(options=opts)
    driver.set_window_size(1366, 768)
    return driver


def random_mouse_move(driver):
    import random as _r
    try:
        w = driver.execute_script("return window.innerWidth;")
        h = driver.execute_script("return window.innerHeight;")
        for _ in range(_r.randint(2, 4)):
            x = _r.randint(50, w - 50)
            y = _r.randint(50, h - 50)
            ActionChains(driver).move_by_offset(x - w // 2, y - h // 2).pause(_r.uniform(0.1, 0.3)).perform()
    except Exception:
        pass


def unwrap_google_url(href):
    if not href:
        return href
    from urllib.parse import urlparse, parse_qs, unquote
    try:
        p = urlparse(href)
        if "google." in p.netloc and p.path.startswith(("/url", "/goto")):
            qs = parse_qs(p.query)
            for key in ("q", "url"):
                if key in qs and qs[key]:
                    return unquote(qs[key][0])
    except Exception:
        pass
    return href


def extract_results(driver, max_results):
    results = []
    # Google result containers
    containers = driver.find_elements(By.CSS_SELECTOR, "div.g, div[data-sokoban-container]")
    seen = set()
    for c in containers:
        try:
            h3 = c.find_element(By.CSS_SELECTOR, "h3")
            title = h3.text.strip()
            a = c.find_element(By.CSS_SELECTOR, "a[href]")
            href = a.get_attribute("href")
            href = unwrap_google_url(href)
            # snippet
            try:
                snippet = c.find_element(By.CSS_SELECTOR, "div.VwiC3b, span.aCOpRe, div[data-sncf]").text.strip()
            except Exception:
                snippet = ""
            if title and href and href not in seen:
                seen.add(href)
                results.append({"title": title, "url": href, "snippet": snippet})
                if len(results) >= max_results:
                    break
        except Exception:
            continue
    # fallback: any h3 with parent link
    if not results:
        for h3 in driver.find_elements(By.CSS_SELECTOR, "h3"):
            try:
                a = h3.find_element(By.XPATH, "./ancestor::a[1]")
                href = unwrap_google_url(a.get_attribute("href"))
                title = h3.text.strip()
                if title and href and href not in seen:
                    seen.add(href)
                    results.append({"title": title, "url": href, "snippet": ""})
                    if len(results) >= max_results:
                        break
            except Exception:
                continue
    return results


def human_scroll(driver, steps=4):
    for _ in range(steps):
        dy = random.randint(250, 500)
        driver.execute_script(f"window.scrollBy(0, {dy});")
        time.sleep(random.uniform(0.4, 1.0))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("query", help="search query")
    ap.add_argument("--max-results", type=int, default=10)
    ap.add_argument("--lang", choices=["de", "en"], default="de")
    ap.add_argument("--headless", action="store_true")
    ap.add_argument("--output", help="write JSON results to file")
    ap.add_argument("--screenshot", help="save screenshot to file")
    ap.add_argument("--scroll", action="store_true", default=True)
    args = ap.parse_args()

    driver = build_driver(headless=args.headless)
    try:
        driver.get(GOOGLE_HOME[args.lang])
        time.sleep(random.uniform(2.0, 3.5))
        random_mouse_move(driver)
        accept_cookies(driver)
        time.sleep(random.uniform(1.0, 2.0))
        random_mouse_move(driver)

        # find search box
        wait = WebDriverWait(driver, 15)
        box = None
        for sel in ["textarea[name='q']", "input[name='q']", "[name='q']"]:
            try:
                box = wait.until(EC.presence_of_element_located((By.CSS_SELECTOR, sel)))
                break
            except Exception:
                continue
        if box is None:
            raise RuntimeError("search box not found")

        # human-like: move + click
        ActionChains(driver).move_to_element(box).pause(random.uniform(0.3, 0.8)).click().perform()
        time.sleep(random.uniform(0.5, 1.0))
        human_type(box, args.query, min_delay=0.06, max_delay=0.22)

        time.sleep(random.uniform(0.8, 1.5))
        box.send_keys(Keys.RETURN)

        # wait for either results or a bot challenge
        deadline = time.time() + 120
        while time.time() < deadline:
            cur = driver.current_url
            if "/sorry/" in cur:
                # give the user a chance to solve manually
                time.sleep(5)
                continue
            try:
                if driver.find_elements(By.CSS_SELECTOR, "#search, div.g, h3"):
                    break
            except Exception:
                pass
            time.sleep(2)
        time.sleep(random.uniform(1.5, 2.5))

        if args.scroll:
            human_scroll(driver)

        results = extract_results(driver, args.max_results)

        if args.screenshot:
            driver.save_screenshot(args.screenshot)

        blocked = "/sorry/" in driver.current_url
        payload = {
            "query": args.query,
            "lang": args.lang,
            "count": len(results),
            "results": results,
            "final_url": driver.current_url,
            "blocked": blocked,
            "note": "Google bot challenge encountered; solve it in the open Firefox window and re-run." if blocked else "",
        }
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        if args.output:
            Path(args.output).write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    finally:
        try:
            driver.quit()
        except Exception:
            pass


if __name__ == "__main__":
    main()
