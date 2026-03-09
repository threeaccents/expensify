defmodule Expensify.Agent.Tools do
  import Ecto.Query

  alias Expensify.Expenses
  alias Expensify.Merchants
  alias Expensify.Merchants.Merchant
  alias Expensify.Repo

  def definitions do
    [
      %{
        "name" => "log_expense",
        "description" => "Log an expense to the database when the user reports spending money.",
        "parameters" => %{
          "type" => "object",
          "properties" => %{
            "merchant_name" => %{
              "type" => "string",
              "description" => "The name of the merchant or place"
            },
            "amount" => %{
              "type" => "number",
              "description" => "The amount spent"
            },
            "currency" => %{
              "type" => "string",
              "description" => "Currency: USD for $ amounts, NIO for C$ amounts"
            },
            "notes" => %{
              "type" => "string",
              "description" => "Optional notes about the expense"
            }
          },
          "required" => ["merchant_name", "amount", "currency"]
        }
      },
      %{
        "name" => "lookup_merchant",
        "description" =>
          "Look up a merchant by name to see if it exists and what category it belongs to.",
        "parameters" => %{
          "type" => "object",
          "properties" => %{
            "merchant_name" => %{
              "type" => "string",
              "description" => "The merchant name to look up"
            }
          },
          "required" => ["merchant_name"]
        }
      },
      %{
        "name" => "save_merchant_category",
        "description" =>
          "Save a category for a merchant. Use after the user tells you what category a new merchant belongs to.",
        "parameters" => %{
          "type" => "object",
          "properties" => %{
            "merchant_name" => %{
              "type" => "string",
              "description" => "The merchant name"
            },
            "category_name" => %{
              "type" => "string",
              "description" =>
                "Category name: Food, Groceries, Transport, Utilities, Health, Entertainment, or Other"
            }
          },
          "required" => ["merchant_name", "category_name"]
        }
      },
      %{
        "name" => "query_expenses",
        "description" =>
          "Query expense totals, counts, or averages for a date range with optional filters.",
        "parameters" => %{
          "type" => "object",
          "properties" => %{
            "start_date" => %{
              "type" => "string",
              "description" => "ISO 8601 start datetime"
            },
            "end_date" => %{
              "type" => "string",
              "description" => "ISO 8601 end datetime"
            },
            "aggregation" => %{
              "type" => "string",
              "enum" => ["sum", "count", "avg"],
              "description" => "Aggregation type"
            },
            "category_id" => %{
              "type" => "string",
              "description" => "Optional category ID filter"
            }
          },
          "required" => ["start_date", "end_date", "aggregation"]
        }
      }
    ]
  end

  def execute("log_expense", args, phone_number) do
    params = %{
      merchant_name: args["merchant_name"],
      amount: Decimal.new(to_string(args["amount"])),
      currency: args["currency"],
      phone_number: phone_number,
      notes: args["notes"],
      occurred_at: parse_datetime(args["occurred_at"])
    }

    case Expenses.log_expense(params) do
      {:ok, expense} ->
        {:ok,
         %{
           "id" => expense.id,
           "amount_usd" => Decimal.to_string(expense.amount_usd),
           "currency" => "USD"
         }}

      {:error, reason} ->
        {:error, inspect(reason)}
    end
  end

  def execute("lookup_merchant", args, _phone_number) do
    name = args["merchant_name"] |> String.trim() |> String.downcase()

    query =
      Merchant.base_query()
      |> Merchant.for_scope(%{})
      |> where([merchant: m], m.name == ^name)

    case Repo.one(query) do
      nil ->
        {:ok, %{"found" => false, "merchant_name" => args["merchant_name"]}}

      merchant ->
        {:ok,
         %{
           "found" => true,
           "merchant_name" => merchant.name,
           "category_id" => merchant.category_id
         }}
    end
  end

  def execute("save_merchant_category", args, _phone_number) do
    case Merchants.save_category(args["merchant_name"], args["category_name"]) do
      {:ok, merchant} ->
        {:ok, %{"merchant_name" => merchant.name, "category_id" => merchant.category_id}}

      {:error, reason} ->
        {:error, inspect(reason)}
    end
  end

  def execute("query_expenses", args, _phone_number) do
    params = %{
      start_date: parse_datetime(args["start_date"]),
      end_date: parse_datetime(args["end_date"]),
      aggregation: args["aggregation"],
      category_id: args["category_id"]
    }

    case Expenses.query_expenses(params) do
      {:ok, result} ->
        total =
          case result.total do
            %Decimal{} = d -> Decimal.to_string(d)
            other -> other
          end

        {:ok,
         %{
           "total" => total,
           "currency" => result.currency,
           "record_count" => result.record_count
         }}

      {:error, reason} ->
        {:error, inspect(reason)}
    end
  end

  def execute(name, _args, _phone_number) do
    {:error, "Unknown tool: #{name}"}
  end

  defp parse_datetime(nil), do: nil

  defp parse_datetime(str) do
    case DateTime.from_iso8601(str) do
      {:ok, dt, _} -> dt
      _ -> nil
    end
  end
end
