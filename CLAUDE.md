# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

`pivot_dhis_tools` is a Python library (>=3.12, built with `uv_build`) of helper functions Pivot uses to talk to DHIS2 instances over the REST API with `requests`. Generic DHIS2 helpers live in `src/pivot_dhis_tools/`; PRIDE-C-specific logic (climate/disease fetches, alert counts, importing data from the Pivot instance into PRIDE-C, dataStore updates, emails) lives in `src/pivot_dhis_tools/pridec/`.

## Commands

Dependencies are managed with `uv` (CI uses `uv sync --locked`, so keep `uv.lock` in sync with `pyproject.toml`).

```bash
uv sync                                   # install package + dev group (pytest, pytest-cov, python-dotenv)
uv run pytest -m "not live"               # offline tests only (what CI runs on every push)
uv run pytest                             # all tests, incl. live ones if TEST_URL/TEST_TOKEN are set
uv run pytest tests/test_post_dataElements.py::test_token_auth_sets_header   # single test
uv run pytest --cov=pivot_dhis_tools      # with coverage
```

## Architecture

- **Public API is `src/pivot_dhis_tools/__init__.py`.** Functions are re-exported there; PRIDE-C ones are renamed with a `pridec_` prefix (e.g. `fetch_climate` → `pridec_fetch_climate`, `update_dataStoreKey` → `pridec_update_key`). Add new public functions to `__init__.py`. 
- **One module per function.** Because `__init__` re-exports the function under the module's name, `pivot_dhis_tools.post_dataElements` resolves to the function, not the module. Tests get the module with `importlib.import_module("pivot_dhis_tools.<module>")` to monkeypatch it.
- **Shared request helpers in `api_helpers.py`:**
  - `_api_auth(user=, pwd=, token=)` → `(headers, auth)`; token (`ApiToken` header) wins over basic auth; raises `ValueError` if neither is supplied. Every API function takes `user`/`pwd`/`token` and calls this before any request.
  - `_raise_for_status(response, action)` logs the DHIS2 response body (where import conflicts/validation errors are explained) before raising. Use it instead of bare `raise_for_status()`.
  - `check_dhis_connection` hits `/api/me` with redirects disabled.
- **Conventions:** URLs are built as `f"{dhis_url.rstrip('/')}/api/..."`; every `requests` call passes an explicit `timeout`; use module-level `logging.getLogger(__name__)`, not `print`; Google-style docstrings with Args/Returns/Raises.
- **Write operations default to `dryRun=True`** (e.g. `post_dataElements`, `delete_dataElements`, the `import_pivot_*` functions). `delete_dataElements` also prompts for `yes` via `input()` before a real delete. Preserve these safety defaults.
- **`pridec/import_pivot.py`** pulls COM (community) and CSB (clinic) case counts from the Pivot DHIS2 instance and posts them to PRIDE-C. `import_pivot_*` fetch + check + post; `fetch_pivot_*_etlhub` fetch + check only (for the ETL hub). Values are validated with `pridec/check_dhis_value.py` before posting.

## Tests

- Tests mirror the source layout (`tests/` and `tests/pridec/`). HTTP is mocked by monkeypatching `mod.requests.get/post` with fakes that capture calls and return hand-built `requests.Response` objects; `launch_analytics` tests also fake `time`.
- **Live tests** are marked `@pytest.mark.live` and `skipif` `TEST_URL`/`TEST_TOKEN` are unset. They must be read-only or `dryRun` only — never write to a real instance (that's why `launch_analytics` has no live test). Each test module calls `load_dotenv()` at module level so the `skipif` sees values from the local `.env`.
- CI: `offline-tests.yml` runs `-m "not live"` on every branch push; `all-tests.yml` runs everything on PRs to `main` using repo secrets. Both test Python 3.12 and 3.13.

## Working rules

- Always plan first: summarize the plan to the user and get approval before changing any files.
- Ask the user questions with the AskUserQuestion tool by default.
- Never run git commands that change the index, commits, branches or remotes (`add`, `rm`, `restore`, `reset`, `stash`, `commit`, `checkout`, `merge`, `rebase`, `push`, `pull`, `fetch`, etc.) unless explicitly asked.
- Run `uv run pytest -m "not live"` before considering a task finished.
- These are partly enforced by `.claude/settings.json`: sessions start in plan mode, the git commands above require user confirmation, a `Stop` hook runs offline tests when Python files have changed, and another `Stop` hook appends one line per session (start time, model, session id, read from the transcript) to `.claude/model-use.log`.

## Releases

Versioning is automated by release-please on `main`: use Conventional Commit prefixes (`feat:`, `fix:`, `chore:`). It bumps `pyproject.toml`, `CHANGELOG.md`, and the package version inside `uv.lock` (via `extra-files` in `release-please-config.json`). Don't bump versions by hand.
