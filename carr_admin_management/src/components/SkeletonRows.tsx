export default function SkeletonRows({
  rows = 6,
  cols = 6,
}: {
  rows?: number;
  cols?: number;
}) {
  return (
    <>
      {Array.from({ length: rows }).map((_, row) => (
        <tr key={row} className="border-t border-line">
          {Array.from({ length: cols }).map((_, col) => (
            <td key={col} className="px-6 py-5">
              <div
                className="h-4 rounded bg-page animate-pulse"
                style={{ width: `${45 + ((row * 31 + col * 17) % 40)}%` }}
              />
            </td>
          ))}
        </tr>
      ))}
    </>
  );
}
