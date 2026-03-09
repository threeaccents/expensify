defmodule Expensify.Agent do
  alias Expensify.Agent.AgentRegistry
  alias Expensify.Agent.AgentSupervisor
  alias Expensify.Agent.ExpenseAgent

  def dispatch(phone_number, message, user) do
    ensure_running(phone_number, user)
    ExpenseAgent.handle_message(phone_number, message)
  end

  defp ensure_running(phone_number, user) do
    case Registry.lookup(AgentRegistry, phone_number) do
      [] ->
        case AgentSupervisor.start_agent(phone_number, user) do
          {:ok, _pid} -> :ok
          {:error, {:already_started, _pid}} -> :ok
          {:error, reason} -> {:error, reason}
        end

      [{_pid, _}] ->
        :ok
    end
  end
end
