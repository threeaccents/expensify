defmodule ExpensifyTest.ContextFactory do
  import ExpensifyTest.ModelFactory

  def add_authorized_user(context, key, opts \\ []) do
    model = insert(:authorized_user, opts)
    Map.put(context, key, model)
  end

  def add_exchange_rate(context, key, opts \\ []) do
    model = insert(:exchange_rate, opts)
    Map.put(context, key, model)
  end

  def add_category(context, key, opts \\ []) do
    model = insert(:category, opts)
    Map.put(context, key, model)
  end

  def add_merchant(context, key, opts \\ []) do
    opts = build_params(context, [:category], opts)

    attrs =
      if Keyword.has_key?(opts, :category) do
        opts
        |> Keyword.put(:category_id, opts[:category].id)
        |> Keyword.delete(:category)
      else
        opts
      end

    model = insert(:merchant, attrs)
    Map.put(context, key, model)
  end

  def add_otp_session(context, key, opts \\ []) do
    opts = build_params(context, [:authorized_user], opts)

    attrs =
      if Keyword.has_key?(opts, :authorized_user) do
        user = opts[:authorized_user]
        opts |> Keyword.put(:phone_number, user.phone_number) |> Keyword.delete(:authorized_user)
      else
        opts
      end

    model = insert(:otp_session, attrs)
    Map.put(context, key, model)
  end

  def add_household_budget(context, key, opts \\ []) do
    model = insert(:household_budget, opts)
    Map.put(context, key, model)
  end

  def add_expense(context, key, opts \\ []) do
    opts = build_params(context, [:merchant, :category, :logged_by], opts)

    attrs =
      opts
      |> resolve_assoc_fk(:merchant, :merchant_id)
      |> resolve_assoc_fk(:category, :category_id)
      |> resolve_assoc_fk(:logged_by, :logged_by_user_id)

    model = insert(:expense, attrs)
    Map.put(context, key, model)
  end

  ######################################################
  ## Internal Helpers ##
  #######################################################

  @doc """
  Build params based on context and explicit input opts.

  Typically opts are either properties or pointers to relationships. Properties are passed through
  as is, known relationships can be passed in exactly or looked up via a pointer.
  """
  @spec build_params(map(), [atom()], input :: Keyword.t()) :: map()
  def build_params(context, associations, input) do
    Enum.reduce(associations, input, fn assoc_name, accum ->
      find_and_merge_association(context, accum, assoc_name)
    end)
  end

  @spec find_and_merge_association(map(), Keyword.t(), atom()) :: Keyword.t()
  def find_and_merge_association(context, input_attributes, association_name) do
    case Keyword.get(input_attributes, association_name) do
      # No input, no overwriting
      nil ->
        input_attributes

      # Not a pointer, just a struct, set it as a param
      %_struct{} = struct ->
        Keyword.put(input_attributes, association_name, struct)

      # Not a pointer, just a list, set it as a param
      [%_struct{}] = data ->
        Keyword.put(input_attributes, association_name, data)

      [%_struct{} | _] = data ->
        Keyword.put(input_attributes, association_name, data)

      # assumed pointer of some sort
      association_input ->
        # build association
        found_association = find_association(context, association_input)

        # merge back into user input, overwriting pointer etc
        Keyword.put(input_attributes, association_name, found_association)
    end
  end

  @doc """
  Find an association in a given context by pointer.

  A pointer looks an awful lot like an ecto preload path it can be:

    * an atom: `find_association(context, :trading_partner)`
    * a list of atoms: `find_association(context, [:rdd1, :rdd2])`
    * a nested path: `find_association(context, [pepsv: [trading_partner: :bu]])`
    * a combination of the above: `... not sure of a real-ish example here`

  """
  # Ex.
  # context
  # |> add_user(:user1)
  # |> add_team(:team1, user: user1)
  def find_association(context, pointer_name) when is_atom(pointer_name) do
    case Map.get(context, pointer_name) do
      nil ->
        raise """
        Unable to find named association in factory setup

        context pointer name: #{pointer_name}
        context keys: #{inspect(Map.keys(context))}
        value at key: nil
        """

      model ->
        model
    end
  end

  def find_association(context, [pointer]) when is_atom(pointer),
    do: [find_association(context, pointer)]

  def find_association(context, [{pointer_path, rest}]) when is_atom(pointer_path) do
    case Map.get(context, pointer_path) do
      nested_context when is_map(nested_context) ->
        find_association(nested_context, rest)

      other ->
        raise """
        Unable to find named association in factory setup

        context pointer path: #{pointer_path}
        context keys: #{inspect(Map.keys(context))}
        value at key: #{inspect(other)}
        """
    end
  end

  def find_association(context, list) when is_list(list) do
    Enum.map(list, &find_association(context, &1))
  end

  def find_association(context, other) do
    raise """
    Unexpected association pointer in factory setup

    context pointer: #{inspect(other)}
    context keys: #{inspect(Map.keys(context))}
    """
  end

  defp resolve_assoc_fk(opts, assoc_key, fk_key) do
    case Keyword.get(opts, assoc_key) do
      nil ->
        opts

      assoc ->
        opts
        |> Keyword.put(fk_key, assoc.id)
        |> Keyword.delete(assoc_key)
    end
  end
end
