defmodule Expensify.Expenses.Expense do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  alias Expensify.Merchants.Merchant
  alias Expensify.Expenses.Category
  alias Expensify.Accounts.AuthorizedUser

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @valid_sources ~w(whatsapp email manual recurring)

  schema "expenses" do
    field :amount_usd, :decimal
    field :amount_original, :decimal
    field :original_currency, :string
    field :exchange_rate_used, :decimal
    field :source, :string
    field :recurring_payment_id, :binary_id
    field :notes, :string
    field :occurred_at, :utc_datetime

    belongs_to :merchant, Merchant
    belongs_to :category, Category
    belongs_to :logged_by, AuthorizedUser, foreign_key: :logged_by_user_id

    timestamps(type: :utc_datetime)
  end

  def changeset(expense, attrs) do
    expense
    |> cast(attrs, [
      :amount_usd,
      :amount_original,
      :original_currency,
      :exchange_rate_used,
      :source,
      :recurring_payment_id,
      :notes,
      :occurred_at,
      :merchant_id,
      :category_id,
      :logged_by_user_id
    ])
    |> validate_required([
      :amount_usd,
      :amount_original,
      :original_currency,
      :source,
      :occurred_at,
      :logged_by_user_id
    ])
    |> validate_inclusion(:source, @valid_sources)
  end

  def base_query do
    from e in __MODULE__, as: :expense
  end

  def for_scope(query, _scope) do
    query
  end
end
