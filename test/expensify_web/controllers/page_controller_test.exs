defmodule ExpensifyWeb.PageControllerTest do
  use ExpensifyWeb.ConnCase

  import Phoenix.LiveViewTest

  test "GET / redirects unauthenticated users to login", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/login"}}} = live(conn, ~p"/")
  end
end
