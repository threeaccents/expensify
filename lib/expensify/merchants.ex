defmodule Expensify.Merchants do
  alias Expensify.Merchants.Actions.SaveMerchantCategory

  def save_category(merchant_name, category_name) do
    case SaveMerchantCategory.perform(%{
           merchant_name: merchant_name,
           category_name: category_name
         }) do
      {:ok, token} -> {:ok, token.merchant}
      {:error, reason} -> {:error, reason}
    end
  end
end
