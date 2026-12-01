defmodule BeamPub.Social.Actor.Inbox do
  alias BeamPub.ActivityPub.Activities.{Accept, Create, Follow}
  alias BeamPub.Social.Actor

  # Public entry point called by BeamPub.Social.Actor
  def handle(%Follow{actor: follower} = follow, state) do
    IO.puts("#{state.username} received follow request from #{follower}.")

    accept = %Accept{
      id: new_id("accept"),
      actor: state.username,
      object: follow
    }

    GenServer.cast(Actor.via(follower), {:inbox, accept})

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

  # Private helpers
  defp record_inbox(state, activity), do: %{state | inbox: [activity | state.inbox]}
  defp new_id(prefix), do: "#{prefix}-#{System.unique_integer([:positive])}"
end
