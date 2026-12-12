defmodule BeamPub.Social.Actor do
  @moduledoc """
  Processus GenServer représentant un utilisateur local et gérant son état interne.

  Spécification ActivityPub (Section 4 - Actors) :
  https://www.w3.org/TR/activitypub/#actor-objects
  """
  use GenServer

  alias BeamPub.Social.Actor.{Inbox, Outbox}
  alias BeamPub.Social.{Actor, Directory}

  defstruct [
    :username,
    inbox: [],
    outbox: [],
    followers: MapSet.new(),
    following: MapSet.new(),
    liked: MapSet.new(),
    announced: MapSet.new()
  ]

  ### API ###

  # a function that checks up the registry entry based ont he username
  def via(username) do
    {:via, Horde.Registry, {BeamPub.ActorRegistry, username}}
  end

  def start_link(username) when is_binary(username) do
    GenServer.start_link(__MODULE__, username, name: via(username))
  end

  # Bob (follower) initie un suivi vers Alice (followee) via son propre Outbox
  def follow(follower, followee) do
    Directory.cast(follower, {:outbox, {:follow, followee}})
  end

  # actor_pid publie un contenu via son Outbox
  def publish(actor, content) do
    Directory.cast(actor, {:outbox, {:publish, content}})
  end

  def like(actor, object) do
    Directory.cast(actor, {:outbox, {:like, object}})
  end

  def announce(actor, object) do
    Directory.cast(actor, {:outbox, {:announce, object}})
  end

  def get_inbox(actor) do
    Directory.call(actor, :get_inbox)
  end

  def get_state(actor) do
    Directory.call(actor, :get_state)
  end

  ### Server Callbacks ###

  @impl true
  def init(username) do
    {:ok, %__MODULE__{username: username}}
  end

  @impl true
  def handle_cast({:outbox, action}, state) do
    IO.puts("📤 [#{state.username} -> OUTBOX] Action : #{inspect(action)}")
    new_state = Outbox.handle(action, state)

    Phoenix.PubSub.broadcast(
      BeamPub.PubSub,
      "timeline:#{state.username}",
      {:state_updated, new_state}
    )

    {:noreply, new_state}
  end

  @impl true
  def handle_cast({:inbox, activity}, state) do
    IO.puts("📥 [INBOX -> #{state.username}] Activité reçue : #{inspect(activity.__struct__)}")
    new_state = Inbox.handle(activity, state)

    Phoenix.PubSub.broadcast(
      BeamPub.PubSub,
      "timeline:#{state.username}",
      {:inbox_updated, new_state.inbox}
    )

    Phoenix.PubSub.broadcast(
      BeamPub.PubSub,
      "timeline:#{state.username}",
      {:state_updated, new_state}
    )

    {:noreply, new_state}
  end

  @impl true
  def handle_call(:get_state, _from, state) do
    {:reply, state, state}
  end

  @impl true
  def handle_call(:get_inbox, _from, state) do
    {:reply, state.inbox, state}
  end
end
