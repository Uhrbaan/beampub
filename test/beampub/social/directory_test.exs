defmodule BeamPub.Social.DirectoryTest do
  @moduledoc """
  Tests for the directory that resolves usernames to actor processes.
  """

  use ExUnit.Case, async: false

  import BeamPub.Eventually

  alias BeamPub.Social.{Actor, Directory}

  setup do
    %{name: "user_#{System.unique_integer([:positive])}"}
  end

  test "ensure_started/1 starts an actor and is idempotent", %{name: name} do
    assert {:ok, pid} = Directory.ensure_started(name)
    assert {:ok, ^pid} = Directory.ensure_started(name)
    assert Process.alive?(pid)
  end

  test "call/2 returns the actor state", %{name: name} do
    assert %Actor{username: ^name} = Directory.call(name, :get_state)
  end

  test "cast/2 starts the actor on demand and processes the message", %{name: name} do
    assert :ok = Directory.cast(name, {:outbox, {:publish, "hi"}})

    eventually(fn -> Directory.call(name, :get_state).outbox != [] end)
  end

  test "supervisor restarts a crashed actor with a new PID", %{name: name} do
    {:ok, old_pid} = Directory.ensure_started(name)
    assert Process.alive?(old_pid)

    Process.exit(old_pid, :kill)

    eventually(fn ->
      case Horde.Registry.lookup(BeamPub.ActorRegistry, name) do
        [{new_pid, _}] -> new_pid != old_pid and Process.alive?(new_pid)
        [] -> false
      end
    end)

    [{new_pid, _}] = Horde.Registry.lookup(BeamPub.ActorRegistry, name)
    assert new_pid != old_pid
    assert Process.alive?(new_pid)
  end
end
