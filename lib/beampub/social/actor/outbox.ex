defmodule BeamPub.Social.Actor.Outbox do
  alias BeamPub.ActivityPub.Activities.{Announce, Create, Follow, Like}
  alias BeamPub.ActivityPub.Objects.Note
  alias BeamPub.Social.{Actor, Directory}

  def handle({:follow, target}, state) do
    activity = %Follow{
      id: "follow-#{System.unique_integer([:positive])}",
      actor: state.username,
      object: target
    }

    Directory.cast(target, {:inbox, activity})

    # FIXME: right now followee does not wait for an accept response before adding the follower
    %{state | outbox: [activity | state.outbox], following: MapSet.put(state.following, target)}
  end

  def handle({:publish, content}, state) do
    IO.puts("#{state.username} posts #{content} to its followers")
    note = %Note{
      id: "note-#{System.unique_integer([:positive])}",
      attributed_to: state.username,
      content: content,
      published: DateTime.utc_now()
    }

    activity = %Create{
      id: "activity-#{System.unique_integer([:positive])}",
      actor: state.username,
      object: note
    }

    Enum.each(state.followers, fn follower ->
      Directory.cast(follower, {:inbox, activity})
    end)

    %{state | outbox: [activity | state.outbox]}
  end

  def handle({:like, object}, state) do
    # Create Like activity
    like = %Like{
      id: "like-#{System.unique_integer([:positive])}",
      actor: state.username,
      object: object
    }

    Directory.cast(object.attributed_to, {:inbox, like})

    # Add Liked object to the liked list of the current actor.
    %{state | liked: MapSet.put(state.liked, object.id)}
  end

  def handle({:announce, object}, state) do
    IO.puts("#{state.username} announces note #{object.id} to its followers")

    activity = %Announce{
      id: "announce-#{System.unique_integer([:positive])}",
      actor: state.username,
      object: object
    }

    Enum.each(state.followers, fn follower ->
      Directory.cast(follower, {:inbox, activity})
    end)

    %{
      state
      | outbox: [activity | state.outbox],
        announced: MapSet.put(state.announced, object.id)
    }
  end
end
