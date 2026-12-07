defmodule BeamPub.Social.Actor.Inbox do
  alias BeamPub.ActivityPub.Activities.{Accept, Announce, Create, Follow, Like}
  alias BeamPub.Social.{Directory}

  # Public entry point called by BeamPub.Social.Actor
  def handle(%Follow{actor: follower} = follow, state) do
    IO.puts("#{state.username} received follow request from #{follower}.")

    accept = %Accept{
      id: new_id("accept"),
      actor: state.username,
      object: follow
    }

    Directory.cast(follower, {:inbox, accept})

    state
    |> record_inbox(follow)
    |> Map.update!(:followers, &MapSet.put(&1, follower))
  end

  def handle(%Create{} = create, state), do: record_inbox(state, create)

  def handle(%Accept{object: %Follow{object: followee}} = accept, state) do
    IO.puts("#{state.username}'s follow request to #{followee} was accepted.")

    state
    |> record_inbox(accept)
    |> Map.update!(:following, &MapSet.put(&1, followee))
  end

  def handle(%Like{actor: liker, object: note} = like, state) do
    IO.puts("#{liker} liked #{state.username}'s note: #{note.id}")

    record_inbox(state, like)
  end

  def handle(%Announce{actor: booster, object: note} = announce, state) do
    IO.puts("#{booster} announced note #{note.id} to #{state.username}")
    record_inbox(state, announce)
  end

  # Private helpers
  defp record_inbox(state, activity), do: %{state | inbox: [activity | state.inbox]}
  defp new_id(prefix), do: "#{prefix}-#{System.unique_integer([:positive])}"
end
