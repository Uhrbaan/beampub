defmodule BeamPub.Social.Directory do
  alias BeamPub.Social.{Supervisor}

  def ensure_started(username) when is_binary(username) do
    case Horde.Registry.lookup(BeamPub.ActorRegistry, username) do
      [{pid, _}] ->
        {:ok, pid}

      [] ->
        case Supervisor.start_actor(username) do
          {:ok, pid} -> {:ok, pid}
          {:error, {:already_started, pid}} -> {:ok, pid}
          error -> error
        end
    end
  end

  def cast(username, message) do
    {:ok, pid} = ensure_started(username)
    GenServer.cast(pid, message)
  end

  def call(username, message) do
    {:ok, pid} = ensure_started(username)
    GenServer.call(pid, message)
  end
end
