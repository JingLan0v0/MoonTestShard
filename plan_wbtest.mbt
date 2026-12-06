///|
test "indexed budget predecessors retain full batch ids and sums" {
  let parents = FixedArray::make(65536, 0)
  assert_true(BudgetParents::remember(parents, 65535, 1023, 65534))
  assert_eq(BudgetParents::predecessor(parents, 65535), (1023, 65534))
  assert_true(!BudgetParents::remember(parents, 65535, 0, 0))
  assert_eq(BudgetParents::predecessor(parents, 65535), (1023, 65534))
  assert_true(BudgetParents::remember(parents, 1, 0, 0))
  assert_eq(BudgetParents::predecessor(parents, 1), (0, 0))
}
