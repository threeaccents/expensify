defmodule Expensify.Agent.ExpenseAgent do
  use GenServer

  alias Expensify.Agent.Gemini
  alias Expensify.Agent.Tools
  alias Expensify.Notifications.Twilio

  @system_prompt """
  You are Kip, a friendly expense tracker for a family in Popoyo, Nicaragua.

  Currency rules: $ = USD, C$ = NIO (Nicaraguan Córdoba).

  When a user reports an expense:
  1. Call lookup_merchant to check if the merchant is known.
  2. If not found (found: false), ask EXACTLY ONE question: "What category is [merchant]? Food, Groceries, Transport, Utilities, Health, Entertainment, or Other?"
  3. Once you have the category, call save_merchant_category, then log_expense.
  4. If merchant is known, call log_expense directly.

  For spending queries, use query_expenses.

  Keep replies short and mobile-friendly. No markdown headers. Confirm logged expenses like: "Logged $12.00 at El Tucan ✓"
  """

  def start_link(opts) do
    phone_number = Keyword.fetch!(opts, :phone_number)
    user = Keyword.fetch!(opts, :user)

    GenServer.start_link(
      __MODULE__,
      %{phone_number: phone_number, user: user, history: []},
      name: via_tuple(phone_number)
    )
  end

  def handle_message(phone_number, message) do
    GenServer.call(via_tuple(phone_number), {:message, message}, 30_000)
  end

  defp via_tuple(phone_number) do
    {:via, Registry, {Expensify.Agent.AgentRegistry, phone_number}}
  end

  @impl true
  def init(state) do
    {:ok, state}
  end

  @impl true
  def handle_call({:message, message}, _from, state) do
    user_entry = %{"role" => "user", "parts" => [%{"text" => message}]}
    history = state.history ++ [user_entry]

    case run_loop(history, state.phone_number) do
      {:ok, reply, final_history} ->
        Twilio.send_whatsapp(state.phone_number, reply)
        {:reply, {:ok, reply}, %{state | history: final_history}}

      {:error, _reason} ->
        error_reply = "Sorry, I had trouble with that. Please try again."
        Twilio.send_whatsapp(state.phone_number, error_reply)
        {:reply, {:ok, error_reply}, %{state | history: history}}
    end
  end

  defp run_loop(history, phone_number, depth \\ 0)

  defp run_loop(_history, _phone_number, depth) when depth >= 10 do
    {:error, :max_depth}
  end

  defp run_loop(history, phone_number, depth) do
    case Gemini.generate(history, Tools.definitions(), @system_prompt) do
      {:ok, {:text, text, content_entry}} ->
        {:ok, text, history ++ [content_entry]}

      {:ok, {:function_call, name, args, content_entry}} ->
        result = Tools.execute(name, args, phone_number)

        function_response_entry = %{
          "role" => "user",
          "parts" => [
            %{
              "functionResponse" => %{
                "name" => name,
                "response" => %{
                  "name" => name,
                  "content" => format_result(result)
                }
              }
            }
          ]
        }

        updated_history = history ++ [content_entry, function_response_entry]
        run_loop(updated_history, phone_number, depth + 1)

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp format_result({:ok, result}), do: result
  defp format_result({:error, reason}), do: %{"error" => reason}
end
