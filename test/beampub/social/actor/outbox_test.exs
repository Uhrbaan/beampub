defmodule BeamPub.Social.Actor.OutboxTest do
  @moduledoc """
  Unit tests for the outbox state transitions.

  `Outbox.handle/2` builds the outgoing activity, updates the actor state and
  fans the activity out to other actors (a side effect). These tests assert
  the returned state and the shape of the produced activities.
  """

  use ExUnit.Case, async: true

  alias BeamPub.Social.Actor
  alias BeamPub.Social.Actor.Outbox
  alias BeamPub.ActivityPub.Activities.{Announce, Create, Follow}
  alias BeamPub.ActivityPub.Objects.Note

  setup do
    %{me: "me_#{System.unique_integer([:positive])}"}
  end

  describe "follow" do
    test "builds a Follow activity and records the followee", %{me: me} do
      target = "target_#{System.unique_integer([:positive])}"

      state = Outbox.handle({:follow, target}, %Actor{username: me})

      assert [%Follow{actor: ^me, object: ^target}] = state.outbox
      assert MapSet.member?(state.following, target)
    end
  end

  describe "publish" do
    test "builds a Create wrapping a Note and adds it to the outbox", %{me: me} do
      state = Outbox.handle({:publish, "hello"}, %Actor{username: me})

      assert [%Create{actor: ^me, object: note}] = state.outbox
      assert %Note{attributed_to: ^me, content: "hello"} = note
      assert is_binary(note.id)
      assert %DateTime{} = note.published
    end
  end

  describe "like" do
    test "records the liked note without adding to the outbox", %{me: me} do
      note = %Note{
        id: "note-1",
        attributed_to: "author_#{System.unique_integer([:positive])}",
        content: "x"
      }

      state = Outbox.handle({:like, note}, %Actor{username: me})

      assert MapSet.member?(state.liked, note.id)
      assert state.outbox == []
    end
  end

  describe "announce" do
    test "builds an Announce and records it in outbox and announced", %{me: me} do
      note = %Note{id: "note-1", attributed_to: "author", content: "x"}

      state = Outbox.handle({:announce, note}, %Actor{username: me})

      assert [%Announce{actor: ^me, object: ^note}] = state.outbox
      assert MapSet.member?(state.announced, note.id)
    end
  end
end
