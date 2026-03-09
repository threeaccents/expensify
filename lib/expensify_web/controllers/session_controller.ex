defmodule ExpensifyWeb.SessionController do
  use ExpensifyWeb, :controller

  @max_age 30 * 24 * 60 * 60

  def create(conn, %{"token" => token}) do
    case Phoenix.Token.verify(ExpensifyWeb.Endpoint, "user_session", token, max_age: @max_age) do
      {:ok, user_id} ->
        conn
        |> put_session(:current_user_id, user_id)
        |> put_resp_cookie("_expensify_remember_me", token,
          max_age: @max_age,
          http_only: true,
          same_site: "Lax"
        )
        |> redirect(to: ~p"/")

      {:error, _reason} ->
        conn
        |> put_flash(:error, "Session expired. Please log in again.")
        |> redirect(to: ~p"/login")
    end
  end
end
