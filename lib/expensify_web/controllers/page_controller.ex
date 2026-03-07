defmodule ExpensifyWeb.PageController do
  use ExpensifyWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
