defmodule Expensify.Accounts do
  import Ecto.Query

  alias Expensify.Accounts.AuthorizedUser
  alias Expensify.Accounts.Actions.CreateAuthorizedUser
  alias Expensify.Accounts.Actions.UpdateAuthorizedUser
  alias Expensify.Repo

  def get_authorized_user_by_phone(phone) do
    query =
      AuthorizedUser.base_query()
      |> AuthorizedUser.for_scope(%{})
      |> where([authorized_user: u], u.phone_number == ^phone)

    case Repo.one(query) do
      nil -> {:error, :not_found}
      user -> {:ok, user}
    end
  end

  def get_authorized_user_by_id(id) do
    query =
      AuthorizedUser.base_query()
      |> AuthorizedUser.for_scope(%{})
      |> where([authorized_user: u], u.id == ^id)

    case Repo.one(query) do
      nil -> {:error, :not_found}
      user -> {:ok, user}
    end
  end

  def list_authorized_users do
    AuthorizedUser.base_query()
    |> AuthorizedUser.for_scope(%{})
    |> Repo.all()
  end

  def create_authorized_user(params) do
    case CreateAuthorizedUser.perform(params) do
      {:ok, token} -> {:ok, token.user}
      {:error, reason} -> {:error, reason}
    end
  end

  def update_authorized_user(user, params) do
    case UpdateAuthorizedUser.perform(%{user: user, params: params}) do
      {:ok, token} -> {:ok, token.updated_user}
      {:error, reason} -> {:error, reason}
    end
  end
end
