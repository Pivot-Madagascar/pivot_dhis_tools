# Tests

Tests for `pivot_dhis_tools`, run with [pytest](https://docs.pytest.org) through `uv`. There are two kinds:

| Kind | Contacts a DHIS2 instance? | Needs credentials? |
|---|---|---|
| **Offline** | No, HTTP calls are replaced with fakes | No |
| **Live** (`@pytest.mark.live`) | Yes, the one at `TEST_URL` | Yes |

## Running the tests

Run these from the repository root:

```bash
uv sync                              # install the package and test dependencies

uv run pytest -m "not live"          # offline tests only
uv run pytest                        # everything; live tests skip if credentials are not set
uv run pytest -m live -rs            # live tests only, showing why any were skipped

uv run pytest tests/test_post_dataElements.py                          # one file
uv run pytest tests/test_post_dataElements.py::test_basic_auth         # one test
uv run pytest -m "not live" --cov=pivot_dhis_tools                     # with coverage
```

Use `-m "not live"` for everyday work. Once your `.env` is set up, plain `uv run pytest` contacts the real instance.

`ERROR` lines in the output of a passing run are normal: some tests trigger HTTP errors on purpose, and log messages are shown as tests run. Check the final summary line.

## Setting up live tests

Create a `.env` file in the repository root:

```
TEST_URL=https://your-test-instance.example.org
TEST_TOKEN=your-dhis2-api-token
```

`.env` is ignored by git. Never commit a token.

`TEST_URL` must be an instance with the PRIDE-C metadata and data. The live tests look for specific items, such as org unit `VtP4BdCeXIo` and data elements with `pridec_*` codes, so they can fail on an instance without them even when the code is correct.

## Layout

Test files mirror the source folders:

- `tests/`: generic DHIS2 helpers in `src/pivot_dhis_tools/`
- `tests/pridec/`: PRIDE-C functions in `src/pivot_dhis_tools/pridec/`

Give every test file a unique name, even across the two folders. They have no `__init__.py`, so pytest cannot import two files with the same name.

## Writing an offline test

Replace `requests.get` or `requests.post` with a fake that records each call, then check what would have been sent:

```python
import importlib

import pytest
import requests

from pivot_dhis_tools import post_dataElements

# Gets the module. `pivot_dhis_tools.post_dataElements` is the function, because
# the package re-exports it under the same name.
mod = importlib.import_module("pivot_dhis_tools.post_dataElements")


def _response(status=200, body=b'{"status": "OK"}'):
    resp = requests.Response()
    resp.status_code = status
    resp._content = body
    return resp


@pytest.fixture
def captured(monkeypatch):
    """Replace requests.post with a fake; return the list of captured calls."""
    calls = []

    def fake_post(url, **kwargs):
        calls.append({"url": url, **kwargs})
        return _response()

    monkeypatch.setattr(mod.requests, "post", fake_post)
    return calls


def test_dry_run_by_default(captured):
    post_dataElements("https://dhis.example.org", payload={"dataValues": []}, token="abc")
    assert "dryRun=true" in captured[0]["url"]
```

For a function that calls the API, cover at least:

- missing credentials raise `ValueError` and no request is made
- token and basic auth are both passed correctly
- the URL and parameters are correct, including when `dhis_url` ends in `/`
- an HTTP error raises `requests.HTTPError`
- for functions that write data, `dryRun` is on by default

## Writing a live test

**Live tests must never change data.** They may only read, or write with `dryRun=True`. If a function can do neither, do not give it a live test. `launch_analytics` has none for this reason.

Every live test needs both decorators, and its file must call `load_dotenv()` at module level so that `skipif` can see the values in `.env`:

```python
import os

import pytest
from dotenv import load_dotenv

from pivot_dhis_tools import get_dataElement_names

load_dotenv()


@pytest.mark.live
@pytest.mark.skipif(not (os.getenv("TEST_URL") and os.getenv("TEST_TOKEN")),
                    reason="TEST_URL / TEST_TOKEN not set")
def test_live_get_names():
    """Read-only: lists dataElement names on TEST_URL."""
    assert get_dataElement_names(os.getenv("TEST_URL"), token=os.getenv("TEST_TOKEN"))
```

## Continuous integration

Both workflows test Python 3.12 and 3.13.

| Workflow | Runs on | Tests |
|---|---|---|
| [`offline-tests.yml`](../.github/workflows/offline-tests.yml) | every branch push | offline only |
| [`all-tests.yml`](../.github/workflows/all-tests.yml) | pull requests to `main` | all, using the `TEST_URL` and `TEST_TOKEN` repository secrets |
