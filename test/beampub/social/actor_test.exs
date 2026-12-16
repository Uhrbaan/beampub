defmodule BeamPub.Social.ActorTest do
  @moduledoc """
  Integration tests for the public `Actor` API. These go through the real
  GenServers (started on demand through `BeamPub.Social.Directory`) and
  exercise the full inbox/outbox cascade between actors.
  """

  use ExUnit.Case, async: false

  import BeamPub.Eventually

  alias BeamPub.Social.{Actor, Directory}
  alias BeamPub.ActivityPub.Activities.{Accept, Announce, Create, Follow, Like}
  alias BeamPub.ActivityPub.Objects.Note

  setup do
    suffix = System.unique_integer([:positive])
    %{alice: "alice_#{suffix}", bob: "bob_#{suffix}"}
  end

  describe "identity" do
    test "an actor is started on demand and registered once per username", %{alice: alice} do
      assert %Actor{username: ^alice} = Actor.get_state(alice)

      {:ok, pid} = Directory.ensure_started(alice)
      {:ok, same_pid} = Directory.ensure_started(alice)

      assert pid == same_pid
      assert Process.alive?(pid)
    end
  end

  describe "follow/2" do
    test "records the relationship on both sides and exchanges Follow/Accept",
         %{alice: alice, bob: bob} do
      assert :ok = Actor.follow(alice, bob)

      eventually(fn -> MapSet.member?(Actor.get_state(alice).following, bob) end)
      eventually(fn -> MapSet.member?(Actor.get_state(bob).followers, alice) end)

      alice_state = Actor.get_state(alice)
      bob_state = Actor.get_state(bob)

      assert Enum.any?(alice_state.outbox, &follow_from?(&1, alice, bob))
      assert Enum.any?(bob_state.inbox, &follow_from?(&1, alice, bob))
      assert Enum.any?(alice_state.inbox, &accept_from?(&1, bob))
    end
  end

  describe "publish/2" do
    test "delivers a Create activity to every follower", %{alice: alice, bob: bob} do
      # alice follows bob, so alice is one of bob's followers.
      Actor.follow(alice, bob)
      eventually(fn -> MapSet.member?(Actor.get_state(bob).followers, alice) end)

      assert :ok = Actor.publish(bob, "hello world")

      eventually(fn -> Enum.any?(Actor.get_inbox(alice), &created?(&1, bob, "hello world")) end)

      assert Enum.any?(Actor.get_state(bob).outbox, &created?(&1, bob, "hello world"))
    end

    test "keeps the post in the author's outbox even without followers", %{alice: alice} do
      assert :ok = Actor.publish(alice, "nobody listens")

      eventually(fn ->
        Enum.any?(Actor.get_state(alice).outbox, &created?(&1, alice, "nobody listens"))
      end)
    end
  end

  describe "like/2" do
    test "notifies the author and records the liked note", %{alice: alice, bob: bob} do
      note = note_for(bob)

      assert :ok = Actor.like(alice, note)

      eventually(fn -> MapSet.member?(Actor.get_state(alice).liked, note.id) end)
      eventually(fn -> Enum.any?(Actor.get_inbox(bob), &liked?(&1, alice, note.id)) end)
    end
  end

  describe "announce/2" do
    test "re-broadcasts a note to the announcer's followers", %{alice: alice, bob: bob} do
      # bob follows alice, so bob is one of alice's followers.
      Actor.follow(bob, alice)
      eventually(fn -> MapSet.member?(Actor.get_state(alice).followers, bob) end)

      note = note_for(alice)

      assert :ok = Actor.announce(alice, note)

      eventually(fn -> MapSet.member?(Actor.get_state(alice).announced, note.id) end)
      eventually(fn -> Enum.any?(Actor.get_inbox(bob), &announced?(&1, alice, note.id)) end)

      assert Enum.any?(Actor.get_state(alice).outbox, &announced?(&1, alice, note.id))
    end
  end

  # --- helpers -------------------------------------------------------------

  defp note_for(author) do
    %Note{
      id: "note-#{System.unique_integer([:positive])}",
      attributed_to: author,
      content: "a note"
    }
  end

  defp follow_from?(%Follow{actor: actor, object: object}, actor, object), do: true
  defp follow_from?(_activity, _actor, _object), do: false

  defp accept_from?(%Accept{actor: actor}, actor), do: true
  defp accept_from?(_activity, _actor), do: false

  defp created?(%Create{actor: actor, object: %Note{content: content}}, actor, content), do: true
  defp created?(_activity, _actor, _content), do: false

  defp liked?(%Like{actor: actor, object: %Note{id: id}}, actor, id), do: true
  defp liked?(_activity, _actor, _id), do: false

  defp announced?(%Announce{actor: actor, object: %Note{id: id}}, actor, id), do: true
  defp announced?(_activity, _actor, _id), do: false
end
