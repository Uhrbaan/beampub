defmodule BeamPub.Eventually do
  @moduledoc """
  Small polling helper for tests.

  Actor interactions are asynchronous: an API call is a `GenServer.cast/2`
  and may cascade into other actors, so state is not observable immediately.
  `eventually/2` retries a condition until it becomes true or a timeout is
  reached.
  """

  import ExUnit.Assertions

  @default_timeout 1_000

  def eventually(fun, timeout \\ @default_timeout) when is_function(fun, 0) do
    deadline = System.monotonic_time(:millisecond) + timeout
    do_eventually(fun, deadline, timeout)
  end

  defp do_eventually(fun, deadline, timeout) do
    cond do
      fun.() ->
        :ok

      System.monotonic_time(:millisecond) >= deadline ->
        flunk("condition not satisfied within #{timeout}ms")

      true ->
        Process.sleep(10)
        do_eventually(fun, deadline, timeout)
    end
  end
end
