# BeamPub

**BeamPub** is a minimal micro-blogging app (a small ActivityPub-inspired social network) built with Elixir and Phoenix LiveView. Each user is an Erlang process (`GenServer`); the UI is a single real-time LiveView (branded *Elixir-Chat* in the browser).

The app currently federates **internally**: instances connect to each other over distributed Erlang, so users on different nodes can follow each other and exchange posts. Outbound HTTP federation with Mastodon/Pleroma is not implemented yet.

## Requirements

- Elixir 1.17+ and Erlang/OTP 26+
- *(multi-node only)* a shared Erlang cookie and reachable node names

## Getting started

```bash
mix setup          # fetch deps, install & build assets
mix phx.server     # or: iex -S mix phx.server
```

Open <http://localhost:4000>, pick a username (e.g. `alice`) and start posting.

### Run several nodes

State (actors, follows, posts) is shared through [Horde](https://hex.pm/packages/horde), so one logical app can run on several nodes. All nodes must use the **same cookie**:

```bash
# Terminal 1
PORT=4000 iex --name node1@127.0.0.1 --cookie secret -S mix phx.server

# Terminal 2
PORT=4001 iex --name node2@127.0.0.1 --cookie secret -S mix phx.server
```

The nodes do not connect automatically — link them once from either node:

```elixir
Node.connect(:"node2@127.0.0.1")   # use the other node's name here
```

Replace the host part with the actual hostname/DNS name when running on different machines (e.g. Docker containers). Use `Node.list/0` to confirm they are connected. Users created on any node become visible to all of them (`alice` on node 1 can follow `bob` on node 2).

## Testing

```bash
mix test
```

## Scripted example (IEx)

With the server running, open `iex -S mix phx.server` and drive the domain directly:

```elixir
alias BeamPub.Social.Actor
alias BeamPub.ActivityPub.Activities.Create

Actor.follow("alice", "bob") # bob accepts automatically
Actor.publish("bob", "Testing likes!")

[%Create{object: note} | _] = Actor.get_inbox("alice")
Actor.like("alice", note)
```

## Project layout

```
lib/
├── beampub/            # domain: pure OTP, no HTTP/HTML
│   ├── application.ex  # supervision tree (PubSub, Horde registry, supervisor, endpoint)
│   ├── social/         # actor GenServers, directory router, Horde supervisor
│   │   └── actor/      # inbox & outbox state transitions
│   └── activitypub/    # activity/object structs (Note, Create, Follow, Accept, Like, Announce)
└── beampub_web/        # Phoenix layer: endpoint, router, TimelineLive, components
```

- **Live UI** — a browser action calls an `Actor` (via `BeamPub.Social.Directory`); state changes are broadcast over `Phoenix.PubSub` to connected LiveViews.
- **Routing** — `Directory` resolves a username to its actor PID through the cluster-wide `Horde.Registry`, starting it on demand. That lookup is what lets users on different nodes talk to each other.

State is kept **in memory**: restarting a node loses the actors it owns.
