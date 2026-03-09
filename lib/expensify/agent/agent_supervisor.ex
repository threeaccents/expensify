defmodule Expensify.Agent.AgentSupervisor do
  use DynamicSupervisor

  alias Expensify.Agent.ExpenseAgent

  def start_link(opts) do
    DynamicSupervisor.start_link(__MODULE__, opts, name: __MODULE__)
  end

  def start_agent(phone_number, user) do
    DynamicSupervisor.start_child(
      __MODULE__,
      {ExpenseAgent, [phone_number: phone_number, user: user]}
    )
  end

  @impl true
  def init(_opts) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end
end
