defmodule Expensify.Workers.SmokeTest do
  use Expensify.DataCase

  use Oban.Testing, repo: Expensify.Repo

  alias Expensify.Workers.Smoke

  describe "perform/1" do
    test "executes successfully via Oban" do
      assert :ok = perform_job(Smoke, %{})
    end

    test "enqueues and executes inline in test mode" do
      assert {:ok, %Oban.Job{state: "completed"}} =
               Oban.insert(Smoke.new(%{}))
    end
  end
end
