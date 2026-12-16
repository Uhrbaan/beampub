defmodule BeamPubWeb.TimelineLiveTest do
  @moduledoc """
  Feature tests for the LiveView: joining, publishing, following and the
  active-user directory.
  """

  use BeamPubWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  setup do
    %{user: "live_#{System.unique_integer([:positive])}"}
  end

  test "renders the join screen", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ "Elixir-Chat"
    assert html =~ "Nom d&#39;utilisateur" or html =~ "Nom d'utilisateur"
  end

  test "joining shows the user's handle", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/")

    html = view |> form("form[phx-submit='join']", %{username: user}) |> render_submit()

    assert html =~ "@#{user}"
  end

  test "publishing a post shows a confirmation", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/")
    view |> form("form[phx-submit='join']", %{username: user}) |> render_submit()

    html = view |> form("form[phx-submit='publish']", %{content: "hello"}) |> render_submit()

    assert html =~ "Message publié"
  end

  test "following a user shows a confirmation", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/")
    view |> form("form[phx-submit='join']", %{username: user}) |> render_submit()

    html = view |> form("form[phx-submit='follow']", %{target: "bob"}) |> render_submit()

    assert html =~ "Demande de suivi envoyée"
  end
end
