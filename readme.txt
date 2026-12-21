Live demo (no installation needed):
    https://enoqqejpomw7a9vjhkwev7.streamlit.app/

No Neo4j and no Ollama are needed to run the website. The app detects that no
database is running and reads the bundled snapshot data/graph_export.json.

1. Install Python 3.12 or newer (3.13 recommended):
       https://www.python.org/downloads/
   During setup tick "Add python.exe to PATH".

2. Copy this whole folder anywhere you like. The path may contain spaces,
   and the folder may be renamed or moved.

3. Double-click  start-app.bat
   The first run creates .venv, installs requirements.txt (needs internet and
   takes a few minutes), then opens http://localhost:8501. Later runs start
   immediately.

To stop everything: stop-app.bat

If Python is not found automatically, run setup.bat once from a console with
the full path to your interpreter:

    setup.bat -Python "C:\full\path\to\python.exe"

MANUAL INSTALL (command line, same result)
Open PowerShell in this folder and run:
    python -m venv .venv
    .\.venv\Scripts\python.exe -m pip install -U pip
    .\.venv\Scripts\python.exe -m pip install -r requirements.txt
    .\.venv\Scripts\python.exe -m streamlit run app.py

If `python` is not on PATH, use the py launcher (`py -3.13`) or the full path
to python.exe. On some machines `python` is the Windows Store placeholder; in
that case install Python from python.org or use setup.bat.
    setup.bat               create .venv + install dependencies (start-app.bat
                            runs this automatically on the first launch)
    start-app.bat           start Neo4j if installed, then Streamlit, then browser
    stop-app.bat            stop Streamlit and Neo4j
    install-autostart.bat   start the app hidden at every login
    remove-autostart.bat    undo the above

Every script resolves its own folder, so nothing has to be edited after the
project is copied to another computer.

Neo4j is optional and auto-detected, in this order:
    %NEO4J_HOME%                    (environment variable, if set)
    %USERPROFILE%\neo4j
    <this folder>\neo4j
    C:\neo4j
If none is found, the launcher skips Neo4j and the app uses the snapshot.

REBUILDING THE DATASET FROM SCRATCH (optional)

Needs: internet access, Ollama + qwen2.5:3b, and (recommended) Neo4j 5.x.
Every script resolves its own folder, so you can run these commands from any
directory (the paths below assume you are in this folder).

Step 1 - collect papers from arXiv
    .\.venv\Scripts\python.exe arxiv_kg_build.py

  Reads the TOPICS table at the top of arxiv_kg_build.py and writes
  data/arxiv_raw/papers_YYYYMMDD_HHMM.json. Useful flags:

      --per-topic 100     papers per topic (default 100)
      --days 900          only papers from the last N days (0 = no limit)
      --topics opd,moe    only these topics
      --out my_run.json   output file name inside data/arxiv_raw

Step 2 - install and verify the local LLM
    https://ollama.com/download
    ollama --version
    ollama pull qwen2.5:3b
    ollama run qwen2.5:3b "hello"        (sanity check, leave with /exit)

Step 3 - extract triples
    .\.venv\Scripts\python.exe extract_triples.py

  Sends each title + abstract to qwen2.5:3b with a JSON-schema constrained
  prompt and writes data/extracted/triples_YYYYMMDD_HHMM.json.
  Task names are lowercased and empty/placeholder values ("null", "N/A", ...)
  are dropped. Useful flags:

      --limit 20          process at most N new papers in this run
      --resume            continue the newest triples_*.json, skip arxiv_ids
                          already extracted, and append new results to it

  Results are checkpointed every 25 papers during a run.

Step 4 - start Neo4j and import the triples
    (start your Neo4j instance, then)
    .\.venv\Scripts\python.exe import_neo4j.py

  The importer also lowercases task names and drops placeholder triples as a
  safety net for older triples files.

  Default connection: bolt://localhost:7687  user neo4j / password
  fyp-neo4j-2026. Override with a .env file (copy .env.example to .env).

Step 5 - export the snapshot used by the app and the cloud deployment
    .\.venv\Scripts\python.exe export_graph_json.py

Step 6 - run the website
    .\.venv\Scripts\python.exe -m streamlit run app.py

  In the app, edges are coloured by relationship type (with a legend in the
  sidebar), and every Research Gaps table has a "Download CSV" button.
  Zoom is limited to 15%-250%; if the graph is dragged completely off-screen
  it re-fits automatically, and the "Reset view" button fits it on demand.

CONFIGURATION
Copy .env.example to .env and edit it to point at another Neo4j / Aura
instance. The defaults match a fresh local Neo4j Community install, so the
file is optional.

Force the bundled snapshot even when Neo4j is running:
    set FYP_FORCE_JSON=1

If Neo4j is installed somewhere unusual, set NEO4J_HOME to its folder and
start-app.bat / stop-app.bat will find it.

PREREQUISITES
  * Windows 10/11, PowerShell
  * Python 3.12+ (developed on 3.13). numpy 2.5.3 and pandas 3.0.5 do not
    install on Python 3.11 or older; relax those two pins in requirements.txt
    if you must use an older interpreter.
  * Neo4j 5.x Community - optional. Without it the app falls back to
    data/graph_export.json and still runs.
  * Ollama - optional, only needed to re-extract triples with the local LLM.


ACCESS FROM OTHER DEVICES
Same Wi-Fi:
    http://<this-pc-lan-ip>:8501        e.g. http://192.168.3.182:8501
    (check the current address with `ipconfig`)

Over the internet, through Tailscale (both devices logged into the same
account):
    http://<tailscale-ip>:8501

Before the first connection from another device, double-click
allow-remote-access.bat once and approve the UAC prompt: it opens TCP 8501 in
Windows Firewall for the private and public profiles.


CLOUD DEPLOYMENT (Streamlit Community Cloud)
  * Source:  GitHub repository jack69960/fyp, branch main
  * URL:     https://enoqqejpomw7a9vjhkwev7.streamlit.app/
  * Data:    the repository copy of data/graph_export.json - no database is
             needed in the cloud
  * Deploy:  every push to main triggers a rebuild; the app sleeps after a
             period of inactivity and wakes up when the URL is opened again

To query a live Neo4j Aura instance instead, add a [neo4j] section with uri /
username / password / database to the app's Secrets in Streamlit Cloud. The
app prefers those secrets when they exist.



 LAYOUT
    app.py                    Streamlit UI (graph explorer + research gaps)
    graph_json.py             pure-Python query layer over the JSON snapshot
    export_graph_json.py      Neo4j -> data/graph_export.json exporter
    import_neo4j.py           triples JSON -> Neo4j importer
    extract_triples.py        Ollama extraction of triples from abstracts
    arxiv_kg_build.py         arXiv harvester for paper metadata
    data/arxiv_raw/           raw paper metadata
    data/extracted/           extracted triples
    data/graph_export.json    graph snapshot consumed by the app
    .streamlit/config.toml    server address / port / theme
    setup.bat, start-app.bat, stop-app.bat, ...   one-click scripts


TROUBLESHOOTING
  * setup.bat says "Python 3.12 or newer was not found"
      Install Python from python.org with "Add to PATH" enabled, or run
      setup.bat -Python "C:\full\path\to\python.exe".

  * "this .venv is broken" when starting
      The .venv was copied from another computer. Delete the .venv folder and
      run setup.bat again.

  * Port 8501 already in use
      Run stop-app.bat, or start with `--server.port 8502`.

  * The graph area is blank
      The graph is drawn with vis-network loaded from a CDN, so the browser
      needs internet access.

  * Sidebar says "bundled snapshot" while Neo4j is running
      Check the credentials in .env, and make sure FYP_FORCE_JSON is not 1.

  * Streamlit starts but the browser does not open
      Open http://localhost:8501 manually.
