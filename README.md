# JobProcessor

HTTP service that accepts a list of tasks with dependencies and returns them in execution order (topological sort), as JSON or as a bash script.

## Running the server

```bash
cd job_processor
mix deps.get
mix compile
iex -S mix
```

The server starts and listens on **port 4000** (configurable in `config/config.exs`). You get an IEx shell in the same process, so you can call modules or debug while testing with curl in another terminal. Stop with `Ctrl+C` twice.

## Manual testing (curl)

**1. Response as JSON (default)**

```bash
curl -X POST http://localhost:4000/jobs \
  -H "Content-Type: application/json" \
  -d @job.json
```

Expected: `200`, body `{"tasks": [...]}` with tasks in execution order (e.g. task-1, task-3, task-2, task-4).

**2. Response as bash script**

```bash
curl -X POST "http://localhost:4000/jobs?format=bash" \
  -H "Content-Type: application/json" \
  -d @job.json
```

Expected: `200`, body starts with `#!/usr/bin/env bash` followed by one command per line.

**3. Inline JSON (without file)**

```bash
curl -X POST http://localhost:4000/jobs \
  -H "Content-Type: application/json" \
  -d '{"tasks":[{"name":"a","command":"echo a","requires":[]},{"name":"b","command":"echo b","requires":["a"]}]}'
```

**4. Error cases**

- Missing `tasks`: `curl -X POST http://localhost:4000/jobs -H "Content-Type: application/json" -d '{}'` → `400`
- Cycle in dependencies: send tasks that reference each other → `422` with `{"error": "Cycle detected: ..."}`

The project includes a sample `job.json` in the project root for the first two examples.

