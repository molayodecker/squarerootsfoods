defmodule Vader.Repo.Migrations.AddCommissionInventory do
  use Ecto.Migration

  def change do
    alter table(:commission_reports) do
      add :inventory, :map, null: false, default: %{}
    end
  end
end
