alias Expensify.Repo

now = DateTime.utc_now() |> DateTime.truncate(:second)

categories = [
  %{name: "Food", emoji: "🍽️", color: "#EF4444", is_system: true},
  %{name: "Groceries", emoji: "🛒", color: "#F59E0B", is_system: true},
  %{name: "Transport", emoji: "🚗", color: "#3B82F6", is_system: true},
  %{name: "Utilities", emoji: "💡", color: "#8B5CF6", is_system: true},
  %{name: "Health", emoji: "🏥", color: "#10B981", is_system: true},
  %{name: "Entertainment", emoji: "🎬", color: "#EC4899", is_system: true},
  %{name: "Other", emoji: "📦", color: "#6B7280", is_system: true}
]

for category <- categories do
  Repo.insert_all(
    "categories",
    [
      Map.merge(category, %{
        id: Ecto.UUID.generate(),
        inserted_at: now,
        updated_at: now
      })
    ],
    on_conflict: :nothing,
    conflict_target: [:name]
  )
end
