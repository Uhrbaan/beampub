defmodule BeamPub.Social.Actor.InboxTest do
  @moduledoc """
  Unit tests for the pure inbox state transitions.

  Each test calls `Inbox.handle/2` directly with an `%Actor{}` state and
  asserts the resulting state. `Follow` also emits an `Accept`, which starts
  the follower actor as a side effect; unique names keep tests isolated.
  """

  use ExUnit.Case, async: true

  alias BeamPub.Social.Actor
  alias BeamPub.Social.Actor.Inbox
  alias BeamPub.ActivityPub.Activities.{Accept, Announce, Create, Follow, Like}
  alias BeamPub.ActivityPub.Objects.Note

  setup do
    %{me: "me_#{System.unique_integer([:positive])}"}
  end

  test "records a Create activity in the inbox", %{me: me} do
    note = %Note{id: "note-1", attributed_to: "bob", content: "hello"}
    create = %Create{id: "create-1", actor: "bob", object: note}

    state = Inbox.handle(create, %Actor{username: me})

    assert state.inbox == [create]
    assert MapSet.size(state.followers) == 0
  end

  test "a Follow adds the follower and records the request", %{me: me} do
    follower = "follower_#{System.unique_integer([:positive])}"
    follow = %Follow{id: "follow-1", actor: follower, object: me}

    state = Inbox.handle(follow, %Actor{username: me})

    assert MapSet.member?(state.followers, follower)
    assert state.inbox == [follow]
  end

  test "an Accept marks the followed actor as followed", %{me: me} do
    followee = "followee_#{System.unique_integer([:positive])}"
    follow = %Follow{id: "follow-1", actor: me, object: followee}
    accept = %Accept{id: "accept-1", actor: followee, object: follow}

    state = Inbox.handle(accept, %Actor{username: me})

    assert MapSet.member?(state.following, followee)
    assert state.inbox == [accept]
  end

  test "a Like is recorded in the inbox", %{me: me} do
    note = %Note{id: "note-1", attributed_to: me, content: "mine"}
    like = %Like{id: "like-1", actor: "bob", object: note}

    state = Inbox.handle(like, %Actor{username: me})

    assert state.inbox == [like]
  end

  test "an Announce is recorded in the inbox", %{me: me} do
    note = %Note{id: "note-1", attributed_to: "alice", content: "theirs"}
    announce = %Announce{id: "announce-1", actor: "bob", object: note}

    state = Inbox.handle(announce, %Actor{username: me})

    assert state.inbox == [announce]
  end

  test "new activities are prepended to the inbox", %{me: me} do
    first = %Create{
      id: "create-1",
      actor: "bob",
      object: %Note{id: "n1", attributed_to: "bob", content: "1"}
    }

    second = %Create{
      id: "create-2",
      actor: "bob",
      object: %Note{id: "n2", attributed_to: "bob", content: "2"}
    }

    state =
      %Actor{username: me}
      |> then(&Inbox.handle(first, &1))
      |> then(&Inbox.handle(second, &1))

    assert state.inbox == [second, first]
  end
end
