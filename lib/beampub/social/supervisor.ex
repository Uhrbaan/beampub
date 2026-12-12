defmodule BeamPub.Social.Supervisor do
  use Horde.DynamicSupervisor

  alias BeamPub.Social.Actor
  alias Horde.DynamicSupervisor

  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one, members: :auto)
  end

  def start_actor(username) do
    DynamicSupervisor.start_child(__MODULE__, {Actor, username})
  end
end
