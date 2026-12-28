import { cn } from "../lib/utils";
import { Badge } from "./ui/badge";

const CATEGORY_PILL_CLASS = "bg-muted px-1.5 text-muted-foreground-strong";

type CategoryBadgeProps = {
  category: string;
};

/** Category pill on service cards and table rows. Stays on one line and truncates long names. */
export function CategoryBadge({ category }: CategoryBadgeProps) {
  return (
    <Badge
      variant="secondary"
      title={category}
      className={cn(CATEGORY_PILL_CLASS, "inline-block max-w-full truncate")}
    >
      {category}
    </Badge>
  );
}

type CategoryBadgesProps = {
  categories: string[];
};

/** The first category, then a "+N" pill for the rest. */
export function CategoryBadges({ categories }: CategoryBadgesProps) {
  const [first, ...rest] = categories;
  if (!first) return null;

  return (
    <>
      <CategoryBadge category={first} />
      {rest.length > 0 && (
        <Badge variant="secondary" title={rest.join(", ")} className={CATEGORY_PILL_CLASS}>
          <span aria-hidden="true">+{rest.length}</span>
          <span className="sr-only">{`${rest.length} more categories: ${rest.join(", ")}`}</span>
        </Badge>
      )}
    </>
  );
}
