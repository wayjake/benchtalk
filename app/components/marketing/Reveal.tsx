import { useEffect, useRef, useState, type CSSProperties, type ElementType, type ReactNode } from "react";

// Fades its content in as it scrolls into view (marketing.css, [data-reveal]). Below the fold
// only: above it, use the mk-rise classes, which play before hydration. Without scripting or
// with Reduce Motion the content is simply shown.
export type RevealKind = "up" | "fade" | "left" | "right" | "scale" | "drop";

export function Reveal({
  as: Tag = "div",
  kind = "up",
  delay = 0,
  className,
  style,
  children,
  ...rest
}: {
  as?: ElementType;
  kind?: RevealKind;
  /** ms, for staggering siblings */
  delay?: number;
  className?: string;
  style?: CSSProperties;
  children?: ReactNode;
  [attr: `aria-${string}` | `data-${string}`]: string | undefined;
}) {
  const ref = useRef<HTMLElement>(null);
  const shown = useInView(ref);
  return (
    <Tag
      ref={ref}
      data-reveal={kind}
      data-shown={shown ? "" : undefined}
      className={className}
      style={{ "--d": `${delay}ms`, ...style } as CSSProperties}
      {...rest}
    >
      {children}
    </Tag>
  );
}

// True once the element has come within 10% of the viewport's bottom edge. Stays true.
export function useInView(ref: React.RefObject<Element | null>, rootMargin = "0px 0px -10% 0px") {
  const [inView, setInView] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!el || inView) return;
    if (typeof IntersectionObserver === "undefined") {
      setInView(true);
      return;
    }
    const io = new IntersectionObserver(
      (entries) => {
        if (entries.some((e) => e.isIntersecting)) {
          setInView(true);
          io.disconnect();
        }
      },
      { rootMargin }
    );
    io.observe(el);
    return () => io.disconnect();
  }, [ref, rootMargin, inView]);
  return inView;
}
